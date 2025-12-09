#!/bin/bash

# Usage:
#   sudo bash setup_nginx_api.sh install api.example.com 8000
#   sudo bash setup_nginx_api.sh undo api.example.com

ACTION=$1
DOMAIN=$2
PORT=$3

NGINX_AVAILABLE="/etc/nginx/sites-available/$DOMAIN"
NGINX_ENABLED="/etc/nginx/sites-enabled/$DOMAIN"

install_dependencies() {
    echo "📦 Checking & installing missing dependencies..."

    # Update once
    apt-get update -y

    if ! command -v nginx >/dev/null 2>&1; then
        echo "➡ Installing NGINX..."
        apt-get install -y nginx
        systemctl enable nginx
        systemctl start nginx
    fi

    if ! command -v certbot >/dev/null 2>&1; then
        echo "➡ Installing Certbot + NGINX plugin..."
        apt-get install -y certbot python3-certbot-nginx
    fi
}

if [ "$ACTION" == "install" ]; then
    if [ -z "$DOMAIN" ] || [ -z "$PORT" ]; then
        echo "Usage: sudo bash setup_nginx_api.sh install <domain> <port>"
        exit 1
    fi

    install_dependencies

    echo "🔧 Creating NGINX config for $DOMAIN on port $PORT..."

    cat > "$NGINX_AVAILABLE" <<EOF
server {
    listen 80;
    server_name $DOMAIN;

    location / {
        proxy_pass http://127.0.0.1:$PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

    echo "🔗 Enabling site…"
    ln -sf "$NGINX_AVAILABLE" "$NGINX_ENABLED"

    echo "🧪 Testing NGINX config…"
    if ! nginx -t; then
        echo "❌ NGINX config test failed!"
        exit 1
    fi

    echo "🔄 Restarting NGINX…"
    systemctl restart nginx

    echo "🔐 Installing SSL via Certbot…"
    certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos -m admin@$DOMAIN

    echo "🎉 Setup complete!"
    echo "Your API is now live at:"
    echo "👉 https://$DOMAIN/"
    exit 0
fi


# -------------------------------------------------------
# UNDO SECTION
# -------------------------------------------------------
if [ "$ACTION" == "undo" ]; then
    if [ -z "$DOMAIN" ]; then
        echo "Usage: sudo bash setup_nginx_api.sh undo <domain>"
        exit 1
    fi

    echo "🧹 Removing NGINX config and SSL for $DOMAIN..."

    rm -f "$NGINX_ENABLED"
    rm -f "$NGINX_AVAILABLE"

    echo "🔄 Restarting NGINX…"
    systemctl restart nginx

    if command -v certbot >/dev/null 2>&1; then
        echo "❗ Removing Certbot certificate…"
        certbot delete --cert-name "$DOMAIN" -n
    fi

    echo "♻ Undo complete for $DOMAIN."
    exit 0
fi

echo "❌ Invalid command.
Usage:
  sudo bash setup_nginx_api.sh install <domain> <port>
  sudo bash setup_nginx_api.sh undo <domain>"
exit 1
