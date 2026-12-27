-- Keep the auth.users trigger aligned with the current profiles schema.
-- directory_visible was removed with the student-directory feature.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
begin
  insert into public.profiles (id, display_name, course, academic_year)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'display_name', ''),
    coalesce(new.raw_user_meta_data ->> 'course', 'MBBS'),
    coalesce(new.raw_user_meta_data ->> 'academic_year', '2nd Year')
  )
  on conflict (id) do nothing;

  return new;
end;
$function$;
