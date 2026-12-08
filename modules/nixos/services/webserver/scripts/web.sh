#!/usr/bin/env bash
set -euo pipefail

VHOST_DIR="/var/lib/apache-vhosts"
CERT_DIR="/var/lib/ssl"
CA_DIR="/var/lib/ssl/ca"

RAW_DOMAIN_EXT="@domainName@"
DOMAIN_EXT="${RAW_DOMAIN_EXT#@domainName@}"
DOMAIN_EXT="${DOMAIN_EXT:-test}"
DOMAIN_EXT="${DOMAIN_EXT#.}"

# ====================================================================
# HELPERS
# ====================================================================
show_help() {
    cat <<EOF
Usage: $(basename "$0") <command> [arguments] [options]

Commands:
  link [domain] [--use <8.3|8.5>]       Link current directory to a local HTTPS PHP domain (default PHP: 8.5)
  link [domain] --port <port|url>       Proxy a local port/URL to a local HTTPS domain
  proxy <port|url> [domain]             Shorthand for 'link [domain] --port <port|url>'
  unlink [domain] [--all]               Unlink current directory, specific domain, interactive list, or all
  links                                 List all active VirtualHost links, modes, and targets
  help                                  Show this help message

Examples:
  $(basename "$0") link                              # Link <folder>.${DOMAIN_EXT} with PHP 8.5
  $(basename "$0") link --use 8.3                    # Link <folder>.${DOMAIN_EXT} with PHP 8.3
  $(basename "$0") link kampus.${DOMAIN_EXT} --use 8.3       # Link kampus.${DOMAIN_EXT} with PHP 8.3
  $(basename "$0") link --port 3000                  # Proxy <folder>.${DOMAIN_EXT} -> http://127.0.0.1:3000
  $(basename "$0") link api --port 8080              # Proxy api.${DOMAIN_EXT} -> http://127.0.0.1:8080
  $(basename "$0") proxy 5173 vite                   # Proxy vite.${DOMAIN_EXT} -> http://127.0.0.1:5173
  $(basename "$0") unlink                            # Unlink <folder>.${DOMAIN_EXT} or pick interactively
  $(basename "$0") unlink kampus.${DOMAIN_EXT}               # Unlink specific domain
  $(basename "$0") unlink --all                      # Purge all VirtualHosts and SSL certs
  $(basename "$0") links                             # Show all active links
EOF
}

normalize_domain() {
    local input="${1:-}"
    if [[ -n "$input" ]]; then
        input=$(echo "$input" | tr '[:upper:]' '[:lower:]')
        if [[ "$input" == *.* ]]; then
            echo "$input"
        else
            echo "${input}.${DOMAIN_EXT}"
        fi
    else
        local raw_name
        raw_name=$(basename "$PWD")
        echo "$(echo "$raw_name" | tr '[:upper:]' '[:lower:]').${DOMAIN_EXT}"
    fi
}

domain_to_slug() {
    local domain="$1"
    local slug="${domain%.${DOMAIN_EXT}}"
    echo "${slug//[^a-z0-9.-]/_}"
}

normalize_proxy_target() {
    local raw="$1"
    if [[ "$raw" =~ ^[0-9]+$ ]]; then
        if (( raw < 1 || raw > 65535 )); then
            echo "❌ Invalid port number: '$raw' (must be between 1 and 65535)." >&2
            return 1
        fi
        echo "http://127.0.0.1:${raw}"
    elif [[ "$raw" =~ ^https?:// ]]; then
        echo "${raw%/}"
    else
        echo "❌ Invalid proxy target: '$raw' (provide a port like 3000 or URL like http://127.0.0.1:3000)." >&2
        return 1
    fi
}

parse_vhost_meta() {
    local conf="$1"
    VHOST_DOMAIN=$(awk 'BEGIN{IGNORECASE=1} /^[[:space:]]*ServerName[[:space:]]+/ {gsub(/"/, "", $2); print $2; exit}' "$conf")

    local proxy_url
    proxy_url=$(awk 'BEGIN{IGNORECASE=1} /^[[:space:]]*ProxyPass[[:space:]]+\/[[:space:]]+/ {print $3; exit}' "$conf")

    if [[ -n "$proxy_url" ]]; then
        VHOST_MODE="proxy"
        VHOST_TARGET="${proxy_url%/}"
    else
        local doc_root php_ver
        doc_root=$(awk 'BEGIN{IGNORECASE=1} /^[[:space:]]*DocumentRoot[[:space:]]+/ {gsub(/"/, "", $2); print $2; exit}' "$conf")
        php_ver=$(sed -n 's/.*php\([0-9]\)\([0-9]\)\.sock.*/\1.\2/p' "$conf" | head -n1)
        VHOST_MODE="PHP ${php_ver:-?}"
        VHOST_TARGET="${doc_root:--}"
    fi
}

remove_ssl_certs() {
    local slug="$1"
    local crt_file="${CERT_DIR}/${slug}.crt"
    local key_file="${CERT_DIR}/${slug}.key"

    if [[ -f "$crt_file" || -f "$key_file" ]]; then
        echo "🔑 Removing dedicated SSL certificates for ${slug}..."
        sudo rm -f "$crt_file" "$key_file"
    fi
}

reload_apache() {
    echo "🔄 Reloading Apache HTTPD configuration..."
    sudo systemctl reload httpd
}

generate_cert() {
    local domain="$1"
    local crt_file="$2"
    local key_file="$3"

    export CAROOT="$CA_DIR"
    echo "🔑 Generating dedicated SSL certificate for ${domain}..."
    mkcert -cert-file "$crt_file" -key-file "$key_file" "$domain" "*.$domain"
    chmod 644 "$crt_file" 2>/dev/null || sudo chmod 644 "$crt_file"
    chmod 600 "$key_file" 2>/dev/null || sudo chmod 600 "$key_file"
}

write_vhost_config() {
    local conf_file="$1"
    local domain="$2"
    local crt_file="$3"
    local key_file="$4"
    local proxy_target="$5"
    local doc_root="$6"
    local socket_path="$7"

    if [[ -n "$proxy_target" ]]; then
        cat <<EOF | sudo tee "$conf_file" > /dev/null
# HTTP -> HTTPS Redirect VHost
<VirtualHost *:80>
    ServerName ${domain}
    ServerAlias *.${domain}

    RewriteEngine On
    RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

# Dedicated HTTPS Reverse Proxy VHost
<VirtualHost *:443>
    ServerName ${domain}
    ServerAlias *.${domain}

    SSLEngine on
    SSLCertificateFile ${crt_file}
    SSLCertificateKeyFile ${key_file}

    ProxyPreserveHost Off
    ProxyPass / ${proxy_target}/ upgrade=websocket retry=0 timeout=5
    ProxyPassReverse / ${proxy_target}/

    <Location />
        Require all granted
    </Location>
</VirtualHost>
EOF
    else
        cat <<EOF | sudo tee "$conf_file" > /dev/null
# HTTP -> HTTPS Redirect VHost
<VirtualHost *:80>
    ServerName ${domain}
    ServerAlias *.${domain}

    RewriteEngine On
    RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

# Dedicated HTTPS PHP VHost
<VirtualHost *:443>
    ServerName ${domain}
    ServerAlias *.${domain}
    DocumentRoot "${doc_root}"

    SSLEngine on
    SSLCertificateFile ${crt_file}
    SSLCertificateKeyFile ${key_file}

    <Directory "${doc_root}">
        Options Indexes FollowSymLinks MultiViews
        AllowOverride All
        Require all granted
        DirectoryIndex index.php index.html
    </Directory>

    <FilesMatch \.php$>
        SetHandler "proxy:unix:${socket_path}|fcgi://localhost"
    </FilesMatch>
</VirtualHost>
EOF
    fi
}

# ====================================================================
# COMMAND: link
# ====================================================================
cmd_link() {
    local custom_domain=""
    local php_version="8.5"
    local php_explicit=false
    local raw_proxy=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --use)
                if [[ -z "${2:-}" || "$2" == -* ]]; then
                    echo "❌ Option --use requires a PHP version (e.g., --use 8.3)."
                    exit 1
                fi
                php_version="$2"
                php_explicit=true
                shift 2
                ;;
            --use=*)
                php_version="${1#*=}"
                php_explicit=true
                shift
                ;;
            -p|--port|--proxy)
                if [[ -z "${2:-}" || "$2" == -* ]]; then
                    echo "❌ Option $1 requires a port number or URL (e.g., $1 3000)."
                    exit 1
                fi
                raw_proxy="$2"
                shift 2
                ;;
            --port=*|--proxy=*)
                raw_proxy="${1#*=}"
                shift
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            -*)
                echo "❌ Unknown option for 'link': $1"
                exit 1
                ;;
            *)
                if [[ -n "$custom_domain" ]]; then
                    echo "❌ Multiple domains provided: '$custom_domain' and '$1'."
                    exit 1
                fi
                custom_domain="$1"
                shift
                ;;
        esac
    done

    if [[ -n "$raw_proxy" && "$php_explicit" == true ]]; then
        echo "❌ Cannot combine --use (PHP-FPM) with --port/--proxy on the same VirtualHost."
        exit 1
    fi

    local proxy_target=""
    local socket_path=""
    local doc_root=""

    if [[ -n "$raw_proxy" ]]; then
        proxy_target=$(normalize_proxy_target "$raw_proxy")
    else
        case "$php_version" in
            8.3) socket_path="/run/phpfpm/php83.sock" ;;
            8.5) socket_path="/run/phpfpm/php85.sock" ;;
            *)
                echo "❌ Unknown PHP version selection: $php_version (supported: 8.3, 8.5)."
                exit 1
                ;;
        esac

        if [[ -d "$PWD/public" ]]; then
            doc_root="$PWD/public"
        else
            doc_root="$PWD"
        fi
    fi

    local domain slug conf_file domain_crt domain_key
    domain=$(normalize_domain "$custom_domain")
    slug=$(domain_to_slug "$domain")

    conf_file="${VHOST_DIR}/${slug}.conf"
    domain_crt="${CERT_DIR}/${slug}.crt"
    domain_key="${CERT_DIR}/${slug}.key"

    generate_cert "$domain" "$domain_crt" "$domain_key"

    if [[ -n "$proxy_target" ]]; then
        echo "🔗 Proxying https://${domain} -> ${proxy_target}..."
    else
        echo "🔗 Binding https://${domain} -> ${doc_root} (PHP ${php_version})..."
    fi

    write_vhost_config "$conf_file" "$domain" "$domain_crt" "$domain_key" "$proxy_target" "$doc_root" "$socket_path"

    if reload_apache; then
        echo "🚀 Success! Your site is live at https://${domain}"
    else
        echo "❌ Apache reload failed! Cleaning invalid VirtualHost..."
        sudo rm -f "$conf_file" "$domain_crt" "$domain_key"
        sudo systemctl reload httpd || true
        exit 1
    fi
}

# ====================================================================
# COMMAND: proxy (shorthand)
# ====================================================================
cmd_proxy() {
    case $# in
        0)
            echo "❌ Usage: $(basename "$0") proxy <port|url> [domain]"
            exit 1
            ;;
        1)
            cmd_link --port "$1"
            ;;
        2)
            if [[ "$1" =~ ^[0-9]+$ || "$1" =~ ^https?:// ]]; then
                cmd_link "$2" --port "$1"
            else
                cmd_link "$1" --port "$2"
            fi
            ;;
        *)
            echo "❌ Too many arguments for 'proxy'. Usage: $(basename "$0") proxy <port|url> [domain]"
            exit 1
            ;;
    esac
}

# ====================================================================
# COMMAND: unlink
# ====================================================================
cmd_unlink() {
    local custom_domain=""
    local unlink_all=false

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all)
                unlink_all=true
                shift
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            -*)
                echo "❌ Unknown option for 'unlink': $1"
                exit 1
                ;;
            *)
                if [[ -n "$custom_domain" ]]; then
                    echo "❌ Multiple domains provided: '$custom_domain' and '$1'."
                    exit 1
                fi
                custom_domain="$1"
                shift
                ;;
        esac
    done

    if [[ "$unlink_all" == true ]]; then
        echo "========================================================="
        echo "🚨 INITIATING BULK UNLINK FOR ALL VIRTUAL HOSTS"
        echo "========================================================="

        if [[ ! -d "$VHOST_DIR" ]] || [[ -z "$(ls -A "$VHOST_DIR" 2>/dev/null)" ]]; then
            echo " 💡 Configuration directory is already clean. Nothing to prune."
            echo "========================================================="
            exit 0
        fi

        echo "🗑️  Wiping all virtual host profile configurations and SSL certs:"
        for conf in "$VHOST_DIR"/*.conf; do
            [[ -e "$conf" ]] || continue
            local filename slug
            filename=$(basename "$conf")
            slug="${filename%.conf}"
            parse_vhost_meta "$conf"

            echo "   -> Removing: ${VHOST_DOMAIN:-$slug}"
            sudo rm -f "$conf"
            remove_ssl_certs "$slug"
        done

        reload_apache
        echo "🚀 Success! All virtual hosts and dedicated SSL certs have been unlinked."
        echo "========================================================="
        exit 0
    fi

    local domain slug conf_file
    domain=$(normalize_domain "$custom_domain")
    slug=$(domain_to_slug "$domain")
    conf_file="${VHOST_DIR}/${slug}.conf"

    if [[ -z "$custom_domain" && ! -f "$conf_file" ]]; then
        echo "========================================================="
        echo "🌐 ACTIVE VIRTUAL HOST LINKS"
        echo "========================================================="

        if [[ ! -d "$VHOST_DIR" ]] || [[ -z "$(ls -A "$VHOST_DIR" 2>/dev/null)" ]]; then
            echo " 💡 No project domains linked yet."
            echo "========================================================="
            exit 0
        fi

        local confs=("$VHOST_DIR"/*.conf)
        echo "Select a virtual host to unlink:"
        echo ""

        local i=1
        for conf in "${confs[@]}"; do
            [[ -e "$conf" ]] || continue
            parse_vhost_meta "$conf"
            printf "  [\033[1;36m%2d\033[0m] %-28s -> %s (%s)\n" "$i" "$VHOST_DOMAIN" "$VHOST_TARGET" "$VHOST_MODE"
            i=$((i + 1))
        done

        echo ""
        printf "  [\033[1;31m q\033[0m] Cancel / Exit\n"
        echo "========================================================="

        read -rp "Enter your selection: " choice
        if [[ "$choice" == "q" || "$choice" == "Q" ]]; then
            echo "❌ Operation cancelled."
            exit 0
        fi

        if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice < i )); then
            conf_file="${confs[$((choice - 1))]}"
            local filename
            filename=$(basename "$conf_file")
            slug="${filename%.conf}"
            parse_vhost_meta "$conf_file"
            domain="${VHOST_DOMAIN:-${slug}.${DOMAIN_EXT}}"
        else
            echo "❌ Invalid selection."
            exit 1
        fi
    fi

    echo "🔍 Probing virtual host configuration..."
    if [[ -f "$conf_file" ]]; then
        echo "🗑️  Removing Apache virtual host entry file for ${domain}..."
        sudo rm -f "$conf_file"
        remove_ssl_certs "$slug"
        reload_apache
        echo "🚀 Success! ${domain} and associated SSL certificates have been unlinked."
    else
        echo "💡 No active virtual host configuration mapped for ${domain} in ${VHOST_DIR}."
    fi
}

# ====================================================================
# COMMAND: links
# ====================================================================
cmd_links() {
    echo "================================================================================"
    echo "🌐 ACTIVE VIRTUAL HOST LINKS"
    echo "================================================================================"

    if [[ ! -d "$VHOST_DIR" ]] || [[ -z "$(ls -A "$VHOST_DIR" 2>/dev/null)" ]]; then
        echo " 💡 No project domains linked yet."
        echo "================================================================================"
        exit 0
    fi

    printf "  %-30s %-10s %s\n" "DOMAIN" "MODE" "TARGET / DOCUMENT ROOT"
    echo "--------------------------------------------------------------------------------"
    for conf in "$VHOST_DIR"/*.conf; do
        [[ -e "$conf" ]] || continue
        parse_vhost_meta "$conf"
        printf "  %-30s %-10s %s\n" "https://${VHOST_DOMAIN}" "$VHOST_MODE" "$VHOST_TARGET"
    done
    echo "================================================================================"
}

# ====================================================================
# ENTRYPOINT DISPATCHER
# ====================================================================
SUBCOMMAND="${1:-}"
case "$SUBCOMMAND" in
    link)
        shift
        cmd_link "$@"
        ;;
    proxy)
        shift
        cmd_proxy "$@"
        ;;
    unlink)
        shift
        cmd_unlink "$@"
        ;;
    links)
        shift
        cmd_links "$@"
        ;;
    ""|-h|--help|help)
        show_help
        ;;
    *)
        echo "❌ Unknown command: $SUBCOMMAND"
        echo "Run '$(basename "$0") --help' for usage."
        exit 1
        ;;
esac
