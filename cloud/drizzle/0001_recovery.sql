CREATE TABLE checkpoints (
  owner TEXT NOT NULL REFERENCES studios(owner),
  revision INTEGER NOT NULL,
  reason TEXT NOT NULL,
  savedAt TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  payload TEXT NOT NULL CHECK(json_valid(payload)),
  PRIMARY KEY(owner,revision)
);
