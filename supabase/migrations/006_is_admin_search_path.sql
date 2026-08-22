-- Pin search_path on the security-relevant helper (advisor 0011).
alter function is_admin() set search_path = public;
