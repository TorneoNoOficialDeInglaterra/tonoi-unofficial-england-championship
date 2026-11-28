REVOKE ALL ON TABLE public.goal_history FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.goal_history TO authenticated;
GRANT ALL ON TABLE public.goal_history TO service_role;
REVOKE ALL ON SEQUENCE public.goal_history_id_seq FROM PUBLIC, anon, authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.goal_history_id_seq TO service_role;