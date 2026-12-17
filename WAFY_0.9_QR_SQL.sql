-- WAFY 0.9 QR setup (already run successfully by the project owner)
ALTER TABLE public.loyalty_accounts ADD COLUMN IF NOT EXISTS qr_token uuid;
UPDATE public.loyalty_accounts SET qr_token = gen_random_uuid() WHERE qr_token IS NULL;
ALTER TABLE public.loyalty_accounts ALTER COLUMN qr_token SET DEFAULT gen_random_uuid(), ALTER COLUMN qr_token SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS loyalty_accounts_qr_token_uidx ON public.loyalty_accounts (qr_token);
COMMENT ON COLUMN public.loyalty_accounts.qr_token IS 'Opaque random identifier encoded in the customer WAFY QR card; never contains customer PII.';
