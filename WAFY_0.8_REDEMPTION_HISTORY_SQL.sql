-- WAFY 0.8: store the exact points spent and support a cloud redemption history.
-- Run this once in Supabase SQL Editor before opening the WAFY 0.8 app.

ALTER TABLE public.reward_redemptions
ADD COLUMN IF NOT EXISTS points_spent integer;

-- Backfill older rows from the matching redeem point transaction when available.
-- The nearest transaction for the same loyalty account within five minutes is used.
UPDATE public.reward_redemptions AS rr
SET points_spent = (
  SELECT pt.points
  FROM public.point_transactions AS pt
  WHERE pt.business_id = rr.business_id
    AND pt.loyalty_account_id = rr.loyalty_account_id
    AND pt.transaction_type = 'redeem'
    AND pt.created_at BETWEEN rr.created_at - interval '5 minutes'
                          AND rr.created_at + interval '5 minutes'
  ORDER BY abs(extract(epoch FROM (pt.created_at - rr.created_at)))
  LIMIT 1
)
WHERE rr.points_spent IS NULL
  AND EXISTS (
    SELECT 1
    FROM public.point_transactions AS pt
    WHERE pt.business_id = rr.business_id
      AND pt.loyalty_account_id = rr.loyalty_account_id
      AND pt.transaction_type = 'redeem'
      AND pt.created_at BETWEEN rr.created_at - interval '5 minutes'
                            AND rr.created_at + interval '5 minutes'
  );

-- Keep the working atomic redemption flow; also persist the exact historical cost.
CREATE OR REPLACE FUNCTION public.wafy_redeem_reward(
  p_business_id uuid,
  p_loyalty_account_id uuid,
  p_reward_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_balance numeric;
  v_cost numeric;
  v_reward_name text;
  v_new_balance numeric;
  v_redemption_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً';
  END IF;

  IF NOT (
    public.is_platform_admin()
    OR public.has_business_role(
      p_business_id,
      ARRAY['owner','admin','manager','staff']::text[]
    )
  ) THEN
    RAISE EXCEPTION 'ليست لديك صلاحية تنفيذ الاستبدال لهذا النشاط';
  END IF;

  SELECT la.points_balance INTO v_balance
  FROM public.loyalty_accounts AS la
  WHERE la.id = p_loyalty_account_id
    AND la.business_id = p_business_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'حساب الولاء غير موجود لهذا النشاط';
  END IF;

  SELECT rw.points_required, rw.name INTO v_cost, v_reward_name
  FROM public.rewards AS rw
  WHERE rw.id = p_reward_id
    AND rw.business_id = p_business_id
    AND rw.is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'المكافأة غير موجودة أو غير مفعلة';
  END IF;

  IF v_cost IS NULL OR v_cost <= 0 THEN
    RAISE EXCEPTION 'تكلفة المكافأة غير صحيحة';
  END IF;

  IF v_balance < v_cost THEN
    RAISE EXCEPTION 'رصيد النقاط غير كافٍ';
  END IF;

  v_new_balance := v_balance - v_cost;

  UPDATE public.loyalty_accounts
  SET points_balance = v_new_balance
  WHERE id = p_loyalty_account_id
    AND business_id = p_business_id;

  INSERT INTO public.reward_redemptions
    (business_id, loyalty_account_id, reward_id, status, created_by, points_spent)
  VALUES
    (p_business_id, p_loyalty_account_id, p_reward_id, 'approved', auth.uid(), v_cost)
  RETURNING id INTO v_redemption_id;

  INSERT INTO public.point_transactions
    (business_id, loyalty_account_id, points, transaction_type, description, created_by)
  VALUES
    (p_business_id, p_loyalty_account_id, v_cost, 'redeem',
     'استبدال مكافأة: ' || v_reward_name, auth.uid());

  RETURN jsonb_build_object(
    'success', true,
    'redemption_id', v_redemption_id,
    'new_balance', v_new_balance
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.wafy_redeem_reward(uuid, uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.wafy_redeem_reward(uuid, uuid, uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.wafy_redeem_reward(uuid, uuid, uuid) TO authenticated;
