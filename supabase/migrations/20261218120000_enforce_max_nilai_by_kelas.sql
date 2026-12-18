CREATE OR REPLACE FUNCTION public.enforce_nilai_max_by_kelas()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_kelas text;
  v_max_nilai numeric := 100;
BEGIN
  SELECT s."Kelas"::text
  INTO v_kelas
  FROM public.santri_kharisma AS s
  WHERE btrim(s."Stambuk"::text) = btrim(NEW.stambuk::text)
  LIMIT 1;

  IF lower(btrim(COALESCE(v_kelas, ''))) IN (
    'iii tsanawiyah',
    'iii aliyah',
    'v-vi ma''had aly'
  ) THEN
    v_max_nilai := 90;
  END IF;

  IF NEW.nilai::numeric > v_max_nilai THEN
    RAISE EXCEPTION 'Nilai untuk kelas % maksimal %', COALESCE(v_kelas, 'lainnya'), v_max_nilai
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS nilai1_enforce_max_by_kelas ON public.nilai1;
CREATE TRIGGER nilai1_enforce_max_by_kelas
  BEFORE INSERT OR UPDATE OF stambuk, nilai
  ON public.nilai1
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_nilai_max_by_kelas();
