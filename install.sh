#!/bin/bash
set -euo pipefail

GREEN='\033[0;32m'
CYAN='\033[1;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO_URL="${SCANBUG_REPO:-https://github.com/angga2103/scanbug.git}"
INSTALL_DIR="/opt/scanbug"

clear || true
echo -e "${CYAN}======================================================${NC}"
echo -e "${GREEN}   AUTO INSTALLER SCANBUG PRO v3.0 (BACKEND & BOT)   ${NC}"
echo -e "${CYAN}======================================================${NC}"
echo -e "${YELLOW}Masukkan konfigurasi Telegram Bot (kosongkan jika hanya API):${NC}"

read -rp "BOT TOKEN (dari @BotFather): " BOT_TOKEN
read -rp "ADMIN ID (Angka ID Telegram Anda): " ADMIN_ID
read -rp "PORT API [default: 3001]: " API_PORT
API_PORT="${API_PORT:-3001}"

echo -e "\n${YELLOW}[1/5] Memperbarui sistem & memasang dependensi dasar...${NC}"
apt-get update -y
apt-get install -y curl git ufw ca-certificates

echo -e "\n${YELLOW}[2/5] Memeriksa Node.js (v20+) & PM2...${NC}"
if ! command -v node >/dev/null 2>&1 || [ "$(node -v | cut -d. -f1 | tr -d v)" -lt 18 ]; then
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
fi
npm install -g pm2

echo -e "\n${YELLOW}[3/5] Mengunduh / memperbarui source Scanbug Pro v3.0...${NC}"
if [ -d "$INSTALL_DIR/.git" ]; then
  git -C "$INSTALL_DIR" pull --ff-only
else
  rm -rf "$INSTALL_DIR"
  git clone --depth 1 "$REPO_URL" "$INSTALL_DIR"
fi

echo -e "\n${YELLOW}[4/5] Memasang dependensi backend & menulis .env...${NC}"
cd "$INSTALL_DIR/backend"
npm install --omit=dev

cat <<EOF > .env
PORT=${API_PORT}
HOST=0.0.0.0
BOT_TOKEN=${BOT_TOKEN}
ADMIN_ID=${ADMIN_ID}
FREE_DAILY_GRAB_LIMIT=3
FREE_DAILY_SCAN_LIMIT=3
CACHE_TTL_HOURS=24
DEFAULT_TCP_TIMEOUT_MS=3000
MAX_PORTS_PER_REQUEST=20
DATA_DIR=./data
EOF
chmod 600 .env

echo -e "\n${YELLOW}[5/5] Mengatur Firewall & menjalankan PM2...${NC}"
ufw allow "${API_PORT}/tcp" >/dev/null 2>&1 || true

pm2 delete scanbug-api >/dev/null 2>&1 || true
pm2 start src/server.js --name "scanbug-api"
pm2 save
pm2 startup systemd -u "$(whoami)" --hp "$HOME" >/dev/null 2>&1 || true

VPS_IP=$(curl -fsS https://ifconfig.me 2>/dev/null || hostname -I | awk '{print $1}')

echo -e "\n${CYAN}======================================================${NC}"
echo -e "${GREEN}      INSTALASI SCANBUG PRO v3.0 SELESAI! 🚀         ${NC}"
echo -e "${CYAN}======================================================${NC}"
echo -e "1. VPS URL untuk Web / APK : ${YELLOW}http://${VPS_IP}:${API_PORT}${NC}"
echo -e "2. Cek Health Endpoint     : ${YELLOW}http://${VPS_IP}:${API_PORT}/health${NC}"
if [ -n "$BOT_TOKEN" ]; then
  echo -e "3. Buka Bot Telegram Anda dan ketik: ${GREEN}/start${NC}"
fi
echo -e "======================================================"
