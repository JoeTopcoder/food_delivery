#!/usr/bin/env bash
# Build the Flutter customer web app and deploy the static output to Vercel.
# Usage:  bash deploy_web.sh           (preview deploy)
#         bash deploy_web.sh --prod    (production: hotbitedelivery.online)
set -e
cd "$(dirname "$0")"

echo "==> Building Flutter web (release)…"
flutter build web --release

echo "==> Copying Vercel config into build output…"
cp web/vercel.json build/web/vercel.json

echo "==> Deploying to Vercel…"
cd build/web
if [ "$1" == "--prod" ]; then
  npx vercel --prod
else
  npx vercel
fi
