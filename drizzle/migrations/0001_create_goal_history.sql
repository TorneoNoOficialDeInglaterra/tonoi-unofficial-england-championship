CREATE TABLE public.goal_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  player_stats_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('baseline', 'insert', 'update', 'delete')),
  player_name text NOT NULL,
  previous_player_name text,
  season_id uuid,
  season_label text,
  team_id uuid,
  team_name text,
  goals_before integer,
  goals_after integer,
  assists_before integer,
  assists_after integer,
  goals_change integer GENERATED ALWAYS AS (COALESCE(goals_after, 0) - COALESCE(goals_before, 0)) STORED,
  assists_change integer GENERATED ALWAYS AS (COALESCE(assists_after, 0) - COALESCE(assists_before, 0)) STORED,
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  recorded_by uuid,
  original_player_created_at timestamptz,
  previous_data jsonb,
  current_data jsonb
);
GRANT SELECT ON public.goal_history TO authenticated;
GRANT ALL ON public.goal_history TO service_role;
GRANT USAGE, SELECT ON SEQUENCE public.goal_history_id_seq TO service_role;
ALTER TABLE public.goal_history ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admins read goal history" ON public.goal_history FOR SELECT TO authenticated USING (private.has_role(auth.uid(), 'admin'::public.app_role));
COMMENT ON TABLE public.goal_history IS 'Append-only audit of player_stats changes. Order by id ASC for registration order. Baseline rows preserve existing totals, not individual historical goals or their unknown order. Snapshots survive season closure and player/team deletion.';
COMMENT ON COLUMN public.goal_history.recorded_at IS 'Time the change was recorded, not the match date or scoring minute.';
COMMENT ON COLUMN public.goal_history.original_player_created_at IS 'Creation time of the aggregate player record, not the date of each goal.';
CREATE INDEX goal_history_player_order_idx ON public.goal_history (player_stats_id, id);
CREATE INDEX goal_history_season_order_idx ON public.goal_history (season_id, id);

INSERT INTO public.goal_history (player_stats_id, action, player_name, season_id, season_label, team_id, team_name, goals_before, goals_after, assists_before, assists_after, original_player_created_at, current_data)
SELECT p.id, 'baseline', p.player_name, p.season_id, s.label, p.team_id, t.name, p.goals, p.goals, p.assists, p.assists, p.created_at, to_jsonb(p)
FROM public.player_stats p
LEFT JOIN public.seasons s ON s.id = p.season_id
LEFT JOIN public.teams t ON t.id = p.team_id
ORDER BY p.created_at, p.id;

CREATE FUNCTION public.record_player_stats_history() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  previous_row jsonb;
  current_row jsonb;
  subject_row jsonb;
BEGIN
  IF TG_OP = 'UPDATE' AND NEW IS NOT DISTINCT FROM OLD THEN
    RETURN NEW;
  END IF;
  IF TG_OP <> 'INSERT' THEN previous_row := to_jsonb(OLD); END IF;
  IF TG_OP <> 'DELETE' THEN current_row := to_jsonb(NEW); END IF;
  subject_row := COALESCE(current_row, previous_row);
  INSERT INTO public.goal_history (
    player_stats_id, action, player_name, previous_player_name,
    season_id, season_label, team_id, team_name,
    goals_before, goals_after, assists_before, assists_after,
    recorded_by, original_player_created_at, previous_data, current_data
  ) VALUES (
    (subject_row->>'id')::uuid, lower(TG_OP), subject_row->>'player_name', previous_row->>'player_name',
    (subject_row->>'season_id')::uuid,
    (SELECT label FROM public.seasons WHERE id = (subject_row->>'season_id')::uuid),
    (subject_row->>'team_id')::uuid,
    (SELECT name FROM public.teams WHERE id = (subject_row->>'team_id')::uuid),
    (previous_row->>'goals')::integer, (current_row->>'goals')::integer,
    (previous_row->>'assists')::integer, (current_row->>'assists')::integer,
    auth.uid(), (subject_row->>'created_at')::timestamptz, previous_row, current_row
  );
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.record_player_stats_history() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER record_player_stats_history AFTER INSERT OR UPDATE OR DELETE ON public.player_stats FOR EACH ROW EXECUTE FUNCTION public.record_player_stats_history();