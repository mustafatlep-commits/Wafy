-- WAFY 0.7: Atomic reward redemption
-- Run once in Supabase SQL Editor.
-- Deduction and both history inserts occur in one PostgreSQL transaction.

create or replace function public.wafy_redeem_reward(
  p_business_id uuid,
  p_loyalty_account_id uuid,
  p_reward_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_balance numeric;
  v_cost numeric;
  v_reward_name text;
  v_new_balance numeric;
  v_redemption_id uuid;
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً';
  end if;

  if not (
    public.is_platform_admin()
    or public.has_business_role(p_business_id, array['owner','admin']::text[])
  ) then
    raise exception 'ليست لديك صلاحية تنفيذ الاستبدال لهذا النشاط';
  end if;

  select la.points_balance into v_balance
    from public.loyalty_accounts as la
   where la.id = p_loyalty_account_id and la.business_id = p_business_id
   for update;
  if not found then raise exception 'حساب الولاء غير موجود لهذا النشاط'; end if;

  select rw.points_required, rw.name into v_cost, v_reward_name
    from public.rewards as rw
   where rw.id = p_reward_id and rw.business_id = p_business_id and rw.is_active = true;
  if not found then raise exception 'المكافأة غير موجودة أو غير مفعلة'; end if;
  if v_cost is null or v_cost <= 0 then raise exception 'تكلفة المكافأة غير صحيحة'; end if;
  if v_balance < v_cost then raise exception 'رصيد النقاط غير كافٍ'; end if;

  v_new_balance := v_balance - v_cost;
  update public.loyalty_accounts set points_balance = v_new_balance
   where id = p_loyalty_account_id and business_id = p_business_id;

  insert into public.reward_redemptions
    (business_id, loyalty_account_id, reward_id, status, created_by)
  values (p_business_id, p_loyalty_account_id, p_reward_id, 'completed', auth.uid())
  returning id into v_redemption_id;

  insert into public.point_transactions
    (business_id, loyalty_account_id, points, transaction_type, description, created_by)
  values (p_business_id, p_loyalty_account_id, v_cost, 'redeem',
          'استبدال مكافأة: ' || v_reward_name, auth.uid());

  return jsonb_build_object('success', true, 'redemption_id', v_redemption_id, 'new_balance', v_new_balance);
end;
$$;

revoke all on function public.wafy_redeem_reward(uuid, uuid, uuid) from public;
revoke all on function public.wafy_redeem_reward(uuid, uuid, uuid) from anon;
grant execute on function public.wafy_redeem_reward(uuid, uuid, uuid) to authenticated;
