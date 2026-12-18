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

  DELETE FROM public.nilai_kelas_max_settings AS existing
  WHERE NOT EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_settings) AS setting(kelas text, max_nilai numeric)
    WHERE btrim(setting.kelas) = existing.kelas
  );

  INSERT INTO public.nilai_kelas_max_settings (kelas, max_nilai, updated_at, updated_by)
  SELECT
    btrim(setting.kelas),
    setting.max_nilai,
    now(),
    (SELECT auth.uid())
  FROM jsonb_to_recordset(p_settings) AS setting(kelas text, max_nilai numeric)
  ON CONFLICT (kelas) DO UPDATE
  SET max_nilai = EXCLUDED.max_nilai,
      updated_at = EXCLUDED.updated_at,
      updated_by = EXCLUDED.updated_by;
END;
$function$;
