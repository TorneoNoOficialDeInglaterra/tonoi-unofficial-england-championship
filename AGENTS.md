# Architecture rules

- Record changes to player statistics in the append-only `goal_history` database trigger, keeping immutable snapshots without foreign keys to deletable statistics; this preserves registration order and season-close history without relying on the client.
- Treat goal-history baseline rows as aggregate snapshots, never as individual goal events; past scoring dates and registration order were not stored and cannot be inferred from player creation dates.