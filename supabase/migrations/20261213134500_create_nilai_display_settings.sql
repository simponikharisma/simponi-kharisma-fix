CREATE TABLE IF NOT EXISTS public.nilai_display_settings (
  id smallint PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  semester smallint NOT NULL DEFAULT 1 CHECK (semester IN (1, 2)),
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);

ALTER TABLE public.nilai_display_settings ENABLE ROW LEVEL SECURITY;

GRANT SELECT, UPDATE ON TABLE public.nilai_display_settings TO authenticated;

DROP POLICY IF EXISTS nilai_display_settings_select_authenticated
  ON public.nilai_display_settings;
CREATE POLICY nilai_display_settings_select_authenticated
  ON public.nilai_display_settings
  FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS nilai_display_settings_update_admin
  ON public.nilai_display_settings;
CREATE POLICY nilai_display_settings_update_admin
  ON public.nilai_display_settings
  FOR UPDATE TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.user_roles
      WHERE user_id = (SELECT auth.uid())
        AND role = 'admin'
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.user_roles
      WHERE user_id = (SELECT auth.uid())
        AND role = 'admin'
    )
  );

INSERT INTO public.nilai_display_settings (id, semester)
VALUES (1, 1)
ON CONFLICT (id) DO NOTHING;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
  ) AND NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'nilai_display_settings'
  ) THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.nilai_display_settings';
  END IF;
END
$$;
