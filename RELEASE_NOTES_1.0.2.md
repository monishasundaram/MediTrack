# MediTrack 1.0.2

## Fix
- Deleting a family circle no longer fails with "family audit events are append-only".
  Circles are now soft deleted; audit records are kept.

## Deploy
1. Run `alembic upgrade head` (migration 0012 adds `family_circles.deleted_at`)
   before the new server starts.
2. Do not downgrade below 0012 once a circle has been deleted.
