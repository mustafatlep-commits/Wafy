# WAFY 0.9 — QR Cards & Scanner

This version builds on WAFY 0.8 and adds QR membership cards plus camera-based QR scanning.

## Database
Run `WAFY_0.9_QR_SQL.sql` once in Supabase SQL Editor. Existing customers and points are preserved. Each loyalty account receives a unique opaque `qr_token`.

## QR behavior
- The membership card renders a QR code containing only the opaque `qr_token` (no name, phone, or balance).
- The scanner looks up the token in the current business' `loyalty_accounts` table and displays the associated customer and balance.
- Lookup remains subject to the existing Supabase Row Level Security policies and signed-in user's permissions.
- Camera access requires HTTPS (or localhost) and browser permission. QR libraries are loaded from public CDNs, so an internet connection is required.

## Install
Extract the ZIP and open `wafy-mvp/index.html` using the same hosting method and Supabase setup as WAFY 0.8. Sign in, open **بطاقة العميل** to display a QR, or **مسح QR** to scan one.
