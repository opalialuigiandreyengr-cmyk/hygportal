-- Migration 0235: Reward Redemption Requests table & RPCs for Mobile App + Admin Desktop

CREATE TABLE IF NOT EXISTS public.reward_redemptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reward_id UUID REFERENCES public.rewards(id) ON DELETE SET NULL,
  reward_name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'General',
  image_url TEXT,
  points_cost INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  redeemed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  auth_user_id UUID,
  user_profile_id UUID,
  employee_id UUID,
  employee_name TEXT,
  department TEXT,
  notes TEXT,
  reviewed_by TEXT,
  reviewed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_reward_redemptions_status_redeemed
  ON public.reward_redemptions (status, redeemed_at DESC);

CREATE INDEX IF NOT EXISTS idx_reward_redemptions_employee
  ON public.reward_redemptions (employee_id, auth_user_id);

ALTER TABLE public.reward_redemptions ENABLE ROW LEVEL SECURITY;

GRANT ALL ON public.reward_redemptions TO anon, authenticated, service_role;

DROP POLICY IF EXISTS "Public select reward_redemptions" ON public.reward_redemptions;
CREATE POLICY "Public select reward_redemptions"
  ON public.reward_redemptions FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "Public insert reward_redemptions" ON public.reward_redemptions;
CREATE POLICY "Public insert reward_redemptions"
  ON public.reward_redemptions FOR INSERT
  TO anon, authenticated
  WITH CHECK (true);

DROP POLICY IF EXISTS "Public update reward_redemptions" ON public.reward_redemptions;
CREATE POLICY "Public update reward_redemptions"
  ON public.reward_redemptions FOR UPDATE
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "Public delete reward_redemptions" ON public.reward_redemptions;
CREATE POLICY "Public delete reward_redemptions"
  ON public.reward_redemptions FOR DELETE
  TO anon, authenticated
  USING (true);

-- 1. Mobile App RPC: Redeem a reward item
CREATE OR REPLACE FUNCTION public.redeem_reward(p_reward_id UUID)
RETURNS TABLE (
  redemption_id UUID,
  reward_id UUID,
  reward_name TEXT,
  image_url TEXT,
  points_cost INTEGER,
  status TEXT,
  redeemed_at TIMESTAMPTZ,
  new_balance NUMERIC
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_auth_id UUID := auth.uid();
  v_profile RECORD;
  v_emp RECORD;
  v_reward RECORD;
  v_account RECORD;
  v_new_balance NUMERIC;
  v_redemption_id UUID;
  v_redeemed_at TIMESTAMPTZ := NOW();
  v_emp_name TEXT;
  v_dept_name TEXT;
BEGIN
  IF v_auth_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required to redeem rewards.';
  END IF;

  SELECT up.id, up.employee_id, up.display_name
  INTO v_profile
  FROM public.user_profiles up
  WHERE up.auth_user_id = v_auth_id
  LIMIT 1;

  IF v_profile.employee_id IS NOT NULL THEN
    SELECT e.id, TRIM(CONCAT_WS(' ', e.first_name, e.last_name)) AS full_name,
           COALESCE(d.name, e.department, 'General') AS dept_name
    INTO v_emp
    FROM public.employees e
    LEFT JOIN public.departments d ON d.id = e.department_id
    WHERE e.id = v_profile.employee_id
    LIMIT 1;
  END IF;

  v_emp_name := COALESCE(NULLIF(TRIM(v_emp.full_name), ''), NULLIF(TRIM(v_profile.display_name), ''), 'Employee');
  v_dept_name := COALESCE(NULLIF(TRIM(v_emp.dept_name), ''), 'General');

  SELECT r.*
  INTO v_reward
  FROM public.rewards r
  WHERE r.id = p_reward_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Reward item not found.';
  END IF;

  IF LOWER(COALESCE(v_reward.status, 'Active')) <> 'active' THEN
    RAISE EXCEPTION 'This reward is currently inactive.';
  END IF;

  IF COALESCE(v_reward.stocks, 0) <= 0 THEN
    RAISE EXCEPTION 'This reward is out of stock.';
  END IF;

  SELECT a.*
  INTO v_account
  FROM public.user_hyg_point_accounts a
  WHERE a.auth_user_id = v_auth_id
     OR (v_profile.employee_id IS NOT NULL AND a.employee_id = v_profile.employee_id)
     OR (v_profile.id IS NOT NULL AND a.user_profile_id = v_profile.id)
  ORDER BY a.updated_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND OR COALESCE(v_account.balance, 0) < COALESCE(v_reward.points_value, 0) THEN
    RAISE EXCEPTION 'Insufficient HYG points balance.';
  END IF;

  v_new_balance := v_account.balance - COALESCE(v_reward.points_value, 0);

  UPDATE public.user_hyg_point_accounts
  SET balance = v_new_balance,
      updated_at = NOW()
  WHERE id = v_account.id;

  UPDATE public.rewards
  SET stocks = GREATEST(0, stocks - 1),
      updated_at = NOW()
  WHERE id = v_reward.id;

  INSERT INTO public.user_hyg_point_transactions (
    account_id,
    user_profile_id,
    auth_user_id,
    employee_id,
    source,
    points,
    status,
    received_at,
    note
  ) VALUES (
    v_account.id,
    COALESCE(v_profile.id, v_account.user_profile_id),
    v_auth_id,
    COALESCE(v_profile.employee_id, v_account.employee_id),
    'Reward Redemption',
    COALESCE(v_reward.points_value, 0),
    'claimed',
    v_redeemed_at,
    'Redeemed: ' || v_reward.product_name
  );

  INSERT INTO public.reward_redemptions (
    reward_id,
    reward_name,
    image_url,
    points_cost,
    status,
    redeemed_at,
    auth_user_id,
    user_profile_id,
    employee_id,
    employee_name,
    department
  ) VALUES (
    v_reward.id,
    v_reward.product_name,
    v_reward.image_url,
    COALESCE(v_reward.points_value, 0),
    'pending',
    v_redeemed_at,
    v_auth_id,
    v_profile.id,
    v_profile.employee_id,
    v_emp_name,
    v_dept_name
  )
  RETURNING id INTO v_redemption_id;

  RETURN QUERY
  SELECT
    v_redemption_id,
    v_reward.id,
    v_reward.product_name,
    v_reward.image_url,
    COALESCE(v_reward.points_value, 0),
    'pending'::TEXT,
    v_redeemed_at,
    v_new_balance;
END;
$$;

-- 2. Admin Desktop RPC: Fetch all redemption requests
CREATE OR REPLACE FUNCTION public.admin_get_reward_redemptions()
RETURNS TABLE (
  id UUID,
  reward_id UUID,
  reward_name TEXT,
  category TEXT,
  image_url TEXT,
  points_cost INTEGER,
  status TEXT,
  redeemed_at TIMESTAMPTZ,
  employee_id UUID,
  employee_name TEXT,
  department TEXT,
  notes TEXT,
  reviewed_by TEXT,
  reviewed_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT
    rr.id,
    rr.reward_id,
    COALESCE(NULLIF(TRIM(rr.reward_name), ''), r.product_name, 'Reward')::TEXT AS reward_name,
    COALESCE(NULLIF(TRIM(rr.category), ''), 'General')::TEXT AS category,
    COALESCE(rr.image_url, r.image_url)::TEXT AS image_url,
    rr.points_cost,
    rr.status,
    rr.redeemed_at,
    rr.employee_id,
    COALESCE(
      NULLIF(TRIM(rr.employee_name), ''),
      NULLIF(TRIM(CONCAT_WS(' ', e.first_name, e.last_name)), ''),
      up.display_name,
      'Employee'
    )::TEXT AS employee_name,
    COALESCE(
      NULLIF(TRIM(rr.department), ''),
      d.name,
      e.department,
      'General'
    )::TEXT AS department,
    COALESCE(rr.notes, '')::TEXT AS notes,
    rr.reviewed_by,
    rr.reviewed_at
  FROM public.reward_redemptions rr
  LEFT JOIN public.rewards r ON r.id = rr.reward_id
  LEFT JOIN public.employees e ON e.id = rr.employee_id
  LEFT JOIN public.departments d ON d.id = e.department_id
  LEFT JOIN public.user_profiles up ON up.id = rr.user_profile_id
  ORDER BY rr.redeemed_at DESC;
END;
$$;

-- 3. Admin Desktop RPC: Approve or Reject a redemption request (refunds points + stock on reject)
CREATE OR REPLACE FUNCTION public.admin_update_reward_redemption_status(
  p_redemption_id UUID,
  p_status TEXT,
  p_notes TEXT DEFAULT NULL,
  p_reviewed_by TEXT DEFAULT 'Super Admin'
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status TEXT := LOWER(TRIM(COALESCE(p_status, '')));
  v_red RECORD;
  v_account_id UUID;
BEGIN
  IF v_status NOT IN ('pending', 'approved', 'rejected') THEN
    RAISE EXCEPTION 'Invalid redemption status: %', p_status;
  END IF;

  SELECT *
  INTO v_red
  FROM public.reward_redemptions
  WHERE id = p_redemption_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  -- If rejecting a pending request, refund points and restore 1 stock
  IF v_red.status = 'pending' AND v_status = 'rejected' THEN
    IF v_red.reward_id IS NOT NULL THEN
      UPDATE public.rewards
      SET stocks = stocks + 1,
          updated_at = NOW()
      WHERE id = v_red.reward_id;
    END IF;

    IF COALESCE(v_red.points_cost, 0) > 0 THEN
      SELECT a.id
      INTO v_account_id
      FROM public.user_hyg_point_accounts a
      WHERE (v_red.auth_user_id IS NOT NULL AND a.auth_user_id = v_red.auth_user_id)
         OR (v_red.employee_id IS NOT NULL AND a.employee_id = v_red.employee_id)
         OR (v_red.user_profile_id IS NOT NULL AND a.user_profile_id = v_red.user_profile_id)
      ORDER BY a.updated_at DESC
      LIMIT 1;

      IF v_account_id IS NOT NULL THEN
        UPDATE public.user_hyg_point_accounts
        SET balance = balance + v_red.points_cost,
            updated_at = NOW()
        WHERE id = v_account_id;

        INSERT INTO public.user_hyg_point_transactions (
          account_id,
          user_profile_id,
          auth_user_id,
          employee_id,
          source,
          points,
          status,
          received_at,
          note
        ) VALUES (
          v_account_id,
          v_red.user_profile_id,
          v_red.auth_user_id,
          v_red.employee_id,
          'Redemption Refund',
          v_red.points_cost,
          'claimed',
          NOW(),
          'Refund for rejected redemption: ' || v_red.reward_name
        );
      END IF;
    END IF;
  END IF;

  UPDATE public.reward_redemptions
  SET status = v_status,
      notes = COALESCE(NULLIF(TRIM(p_notes), ''), notes),
      reviewed_by = p_reviewed_by,
      reviewed_at = NOW(),
      updated_at = NOW()
  WHERE id = p_redemption_id;

  RETURN TRUE;
END;
$$;

-- 4. Admin Desktop RPC: Delete a redemption request record
CREATE OR REPLACE FUNCTION public.admin_delete_reward_redemption(
  p_redemption_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  DELETE FROM public.reward_redemptions WHERE id = p_redemption_id;
  RETURN FOUND;
END;
$$;

GRANT EXECUTE ON FUNCTION public.redeem_reward(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_get_reward_redemptions() TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_update_reward_redemption_status(UUID, TEXT, TEXT, TEXT) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_delete_reward_redemption(UUID) TO anon, authenticated, service_role;

NOTIFY pgrst, 'reload schema';
