-- Migration 0234: Badge Award Requisitions table for manager-submitted badge award requests

CREATE TABLE IF NOT EXISTS public.badge_award_requisitions (
  id TEXT PRIMARY KEY DEFAULT 'breq_' || extract(epoch from now())::bigint || '_' || floor(random() * 1000)::text,
  badge_id TEXT REFERENCES public.badges(id) ON DELETE SET NULL,
  badge_title TEXT NOT NULL,
  badge_icon TEXT NOT NULL DEFAULT 'star',
  custom_image_path TEXT,
  badge_icon_bg_color TEXT NOT NULL DEFAULT '#FEF3C7',
  badge_icon_color TEXT NOT NULL DEFAULT '#D97706',
  points INT NOT NULL DEFAULT 0,
  employee_id TEXT NOT NULL,
  employee_name TEXT NOT NULL,
  employee_department TEXT NOT NULL DEFAULT 'General',
  employee_avatar_color TEXT NOT NULL DEFAULT '#2563EB',
  employee_photo_url TEXT,
  requested_by_id TEXT,
  requested_by_name TEXT NOT NULL,
  requested_by_role TEXT,
  reason TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  reviewed_by TEXT,
  reviewed_at TIMESTAMPTZ,
  review_note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_badge_award_requisitions_status_created
  ON public.badge_award_requisitions (status, created_at DESC);

ALTER TABLE public.badge_award_requisitions ENABLE ROW LEVEL SECURITY;

GRANT ALL ON public.badge_award_requisitions TO authenticated;
GRANT ALL ON public.badge_award_requisitions TO anon;
GRANT ALL ON public.badge_award_requisitions TO service_role;

DROP POLICY IF EXISTS "Public select badge_award_requisitions" ON public.badge_award_requisitions;
CREATE POLICY "Public select badge_award_requisitions"
  ON public.badge_award_requisitions FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Public insert badge_award_requisitions" ON public.badge_award_requisitions;
CREATE POLICY "Public insert badge_award_requisitions"
  ON public.badge_award_requisitions FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Public update badge_award_requisitions" ON public.badge_award_requisitions;
CREATE POLICY "Public update badge_award_requisitions"
  ON public.badge_award_requisitions FOR UPDATE
  USING (true);

DROP POLICY IF EXISTS "Public delete badge_award_requisitions" ON public.badge_award_requisitions;
CREATE POLICY "Public delete badge_award_requisitions"
  ON public.badge_award_requisitions FOR DELETE
  USING (true);

notify pgrst, 'reload schema';
