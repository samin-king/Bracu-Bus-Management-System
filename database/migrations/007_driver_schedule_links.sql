-- An administrator links independently verified staff records. Never infer by name or ID.
CREATE TABLE driver_schedule_links (
  driver_id integer PRIMARY KEY REFERENCES drivers(id) ON DELETE CASCADE,
  transport_driver_id bigint NOT NULL UNIQUE REFERENCES transport_drivers(id) ON DELETE CASCADE
);
