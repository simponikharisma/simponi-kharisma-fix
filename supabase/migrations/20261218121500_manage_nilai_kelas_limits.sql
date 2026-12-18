CREATE TABLE IF NOT EXISTS public.nilai_kelas_max_settings (
  kelas text PRIMARY KEY CHECK (btrim(kelas) <> ''),
  max_nilai numeric NOT NULL CHECK (max_nilai >= 0 AND max_nilai <= 100),
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS nilai_kelas_max_settings_kelas_normalized_idx
  ON public.nilai_kelas_max_settings (
    lower(regexp_replace(replace(replace(btrim(kelas), '–', '-'), '—', '-'), '[[:space:]]+', ' ', 'g'))
  );

ALTER TABLE public.nilai_kelas_max_settings ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON TABLE public.nilai_kelas_max_settings TO authenticated;

DROP POLICY IF EXISTS nilai_kelas_max_settings_select_authenticated
  ON public.nilai_kelas_max_settings;
CREATE POLICY nilai_kelas_max_settings_select_authenticated
  ON public.nilai_kelas_max_settings
  FOR SELECT TO authenticated
  USING (true);

INSERT INTO public.nilai_kelas_max_settings (kelas, max_nilai)
VALUES
  ('III Tsanawiyah', 90),
  ('III Aliyah', 90),
  ('V-VI Ma''had Aly', 90)
ON CONFLICT (kelas) DO NOTHING;

CREATE OR REPLACE FUNCTION public.replace_nilai_kelas_max_settings(p_settings jsonb)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.user_roles
    WHERE user_id = (SELECT auth.uid())
      AND role = 'admin'
  ) THEN
    RAISE EXCEPTION 'Hanya admin yang dapat mengubah batas nilai'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  IF jsonb_typeof(p_settings) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Daftar batas nilai harus berupa array'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_settings) AS setting(kelas text, max_nilai numeric)
    WHERE NULLIF(btrim(setting.kelas), '') IS NULL
      OR setting.max_nilai IS NULL
      OR setting.max_nilai < 0
      OR setting.max_nilai > 100
  ) THEN
    RAISE EXCEPTION 'Nama kelas wajib diisi dan batas nilai harus antara 0 sampai 100'
      USING ERRCODE = 'check_violation';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_settings) AS setting(kelas text, max_nilai numeric)
    GROUP BY lower(regexp_replace(
      replace(replace(btrim(setting.kelas), '–', '-'), '—', '-'),
      '[[:space:]]+',
      ' ',
      'g'
    ))
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Nama kelas pada daftar batas nilai tidak boleh duplikat'
      USING ERRCODE = 'unique_violation';
  END IF;

  DELETE FROM public.nilai_kelas_max_settings;

  INSERT INTO public.nilai_kelas_max_settings (kelas, max_nilai, updated_at, updated_by)
  SELECT
    btrim(setting.kelas),
    setting.max_nilai,
    now(),
    (SELECT auth.uid())
  FROM jsonb_to_recordset(p_settings) AS setting(kelas text, max_nilai numeric);
END;
$function$;

REVOKE ALL ON FUNCTION public.replace_nilai_kelas_max_settings(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.replace_nilai_kelas_max_settings(jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.enforce_nilai_max_by_kelas()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_kelas text;
  v_max_nilai numeric;
BEGIN
  SELECT s."Kelas"::text
  INTO v_kelas
  FROM public.santri_kharisma AS s
  WHERE btrim(s."Stambuk"::text) = btrim(NEW.stambuk::text)
  LIMIT 1;

  SELECT setting.max_nilai
  INTO v_max_nilai
  FROM public.nilai_kelas_max_settings AS setting
  WHERE lower(regexp_replace(
    replace(replace(btrim(setting.kelas), '–', '-'), '—', '-'),
    '[[:space:]]+',
    ' ',
    'g'
  )) = lower(regexp_replace(
    replace(replace(btrim(v_kelas), '–', '-'), '—', '-'),
    '[[:space:]]+',
    ' ',
    'g'
  ))
  LIMIT 1;

  v_max_nilai := COALESCE(v_max_nilai, 100);

  IF NEW.nilai::numeric > v_max_nilai THEN
    RAISE EXCEPTION 'Nilai untuk kelas % maksimal %', COALESCE(v_kelas, 'lainnya'), v_max_nilai
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$function$;
