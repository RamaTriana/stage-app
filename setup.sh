#!/usr/bin/env bash
# STAGE one-click setup for macOS/Linux:  bash setup.sh
set -e
node -e 'const [a,b]=process.versions.node.split(".").map(Number); if(a<22||(a===22&&b<18)){console.error("Node terlalu lama: install Node 22 LTS terbaru");process.exit(1)}'
if [ ! -f .env.local ]; then cp .env.example .env.local; echo "Dibuat .env.local - isi kuncinya dulu (lihat README), lalu jalankan lagi."; exit 0; fi
npm install && npm test && npm run dev
