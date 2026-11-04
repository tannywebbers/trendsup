# Database schema snapshot

`schema.sql` is the authoritative schema of the connected (external) database,
dumped directly from it: tables, functions, triggers, RLS policies, and grants.

## Rule

**After every database change, regenerate this snapshot.** From a shell with
`psql`/`pg_dump` credentials:

```bash
export PGHOST="db.<project-ref>.supabase.co" PGPORT=5432 PGUSER=postgres \
        PGPASSWORD="<db-password>" PGSSLMODE=require
pg_dump --schema-only --schema=public --no-owner --no-comments > /dev-server/database/schema.sql
```

Or ask the AI assistant to update it — this is part of every migration task.

## Working agreement (also in the root `AGENTS.md`)

1. Database first: create/alter tables, functions, triggers, and policies
   before writing the app code that uses them.
2. Apply changes directly to the connected database (no `.sql` files may be
   left in the repository), then refresh this snapshot.
3. Verify every change by exercising it at the database level before testing
   the UI.
