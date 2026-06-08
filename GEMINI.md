You are a senior full-stack engineer. Build a minimal correlation dashboard for a duck quality inspection system.

---

## GOAL

Show the relationship between:
"How many panic/stress events occurred on a farm → how much defect % appeared at factory inspection"

Hypothesis to visualize: **More stress events (especially level 2) = higher old_scratch defect rate**

---

## TECH STACK

- Next.js 14 (App Router, TypeScript)
- PostgreSQL via Docker
- `pg` (node-postgres) for DB queries — NO ORM
- Recharts for charts
- Tailwind CSS — minimal palette only

---

## DOCKER SETUP

Create `docker-compose.yml`:
```yaml
services:
  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: duck_qc
      POSTGRES_USER: admin
      POSTGRES_PASSWORD: secret
    ports:
      - "5432:5432"
    volumes:
      - ./init.sql:/docker-entrypoint-initdb.d/01_schema.sql
      - ./seed.sql:/docker-entrypoint-initdb.d/02_seed.sql
      - pgdata:/var/lib/postgresql/data

  app:
    build: .
    ports:
      - "3000:3000"
    environment:
      DATABASE_URL: postgres://admin:secret@db:5432/duck_qc
    depends_on:
      - db

volumes:
  pgdata:
```

---

## DATABASE SCHEMA (already provided — do not recreate)

The following tables already exist via init.sql:
- `farm_entry_logs` (id, lot_code, location, total_weight, created_at)
- `farm_stress_events` (id, lot_code, event_time, stress_level [1|2], notes)
- `factory_duck_scratch_bruise` (id, lot_code, sub_lot_code, license_plate, duck_sequence, inspection_date, old_scratch, new_scratch, pink_bruise, dark_bruise)

---

## SEED DATA RULES (write seed.sql)

Generate 10 farms: LOT-2026-001 to LOT-2026-010
Each farm: 10,000 ducks, inspection dates between 2026-03-15 and 2026-04-10

**Group A — LOW STRESS (LOT-001 to LOT-005):**
- 8–12 stress events per farm, level 1 only, spread across 42 days
- ~22% of ducks defective total
- old_scratch in ~20% of defective ducks

**Group B — HIGH STRESS (LOT-006 to LOT-010):**
- 18–25 stress events per farm, mix of level 1 + 3–5 level 2 events
- Level 2 events often cluster at night (20:00–23:00)
- ~37% of ducks defective total
- old_scratch in ~60% of defective ducks (key correlation signal)

Example level 2 cluster pattern (reference):
  2026-03-23 21:50 level 1
  2026-03-23 21:59 level 1
  2026-03-23 22:11 level 1
  2026-03-23 22:37 level 1
  2026-03-23 23:08 level 2  ← escalation

---

## MAIN QUERY (use exactly this in the API route)

```sql
SELECT
  f.lot_code,
  f.location,
  COUNT(DISTINCT se.id)                                                        AS stress_count,
  COUNT(DISTINCT CASE WHEN se.stress_level = 2 THEN se.id END)                AS severe_count,
  COUNT(d.id)                                                                  AS total_ducks,
  ROUND(
    COUNT(CASE WHEN d.old_scratch > 0 OR d.new_scratch > 0
                    OR d.pink_bruise > 0 OR d.dark_bruise > 0 THEN 1 END)
    * 100.0 / NULLIF(COUNT(d.id), 0), 1)                                       AS defect_pct,
  ROUND(COUNT(CASE WHEN d.old_scratch > 0 THEN 1 END)
    * 100.0 / NULLIF(COUNT(d.id), 0), 1)                                       AS old_scratch_pct
FROM farm_entry_logs f
LEFT JOIN farm_stress_events se ON f.lot_code = se.lot_code
LEFT JOIN factory_duck_scratch_bruise d  ON f.lot_code = d.lot_code
GROUP BY f.lot_code, f.location
ORDER BY stress_count ASC;
```

Expose this via `GET /api/correlation` — return JSON array.

---

## DASHBOARD PAGE: `/` (page.tsx)

### Layout (single page, no nav)

```
┌─────────────────────────────────────────────┐
│  Farm Stress × Defect Correlation           │
│  duck QC · CPF · 2026                       │
├───────────┬───────────┬─────────────────────┤
│ 10 Farms  │ avg 18.2  │ R² = 0.87           │
│ analyzed  │ stress ev │ correlation          │
├───────────┴───────────┴─────────────────────┤
│                                             │
│   [SCATTER PLOT — main chart]               │
│   X: Total stress events                   │
│   Y: Defect %                               │
│   • each dot = 1 farm                       │
│   • dot size = severe_count (level 2)       │
│   • trend line (linear regression)          │
│   • hover tooltip: lot_code, defect%, stress│
│                                             │
├─────────────────────────────────────────────┤
│   [SECONDARY CHART — bar]                   │
│   X: lot_code  Y: stacked bar               │
│     old_scratch% (dark) / new_scratch% /    │
│     pink_bruise% / dark_bruise% (lightest)  │
├─────────────────────────────────────────────┤
│   [TABLE]                                   │
│   Lot | Location | Stress | Severe | Defect%│
│   sorted by stress_count asc               │
└─────────────────────────────────────────────┘
```

### Design tokens (Tailwind only — strictly minimal)

```
Background : bg-white / bg-zinc-50
Text       : text-zinc-900 / text-zinc-500
Border     : border-zinc-200
Numbers    : font-mono text-sm
Accent     : bg-zinc-900 (trend line, active state)
Chart dots : fill="#18181b" (low stress) fill="#71717a" (high stress)
Trend line : stroke="#18181b" strokeDasharray="4 2"
NO: colors, gradients, shadows, rounded-xl, animations
```

### Trend line calculation (do in frontend)

Implement simple linear regression in TypeScript:
```ts
function linearRegression(points: {x: number, y: number}[]) {
  const n = points.length
  const sumX = points.reduce((a, p) => a + p.x, 0)
  const sumY = points.reduce((a, p) => a + p.y, 0)
  const sumXY = points.reduce((a, p) => a + p.x * p.y, 0)
  const sumXX = points.reduce((a, p) => a + p.x * p.x, 0)
  const slope = (n * sumXY - sumX * sumY) / (n * sumXX - sumX * sumX)
  const intercept = (sumY - slope * sumX) / n
  const r2 = /* calculate pearson R² */
  return { slope, intercept, r2 }
}
```
Display R² in summary card as "R² = 0.xx" — this is the headline insight number.

---

## INSIGHT CALLOUT (below scatter plot)

Add a single sentence insight box:
```
"ทุกๆ 5 ครั้งที่เป็ดตกใจ → defect rate เพิ่มขึ้น ~{slope*5:.1f}%"
```
Calculate from regression slope dynamically.

---

## FILE STRUCTURE

```
/
├── docker-compose.yml
├── Dockerfile
├── init.sql           ← schema (provided)
├── seed.sql           ← generate this
├── app/
│   ├── page.tsx       ← dashboard
│   ├── api/
│   │   └── correlation/route.ts
│   └── lib/
│       └── db.ts      ← pg Pool singleton
├── package.json
└── .env.local
```

Do not use Prisma, Drizzle, or any ORM. Use raw `pg` queries only.
Do not use any UI component library (shadcn, MUI, etc.).
Tailwind utility classes only.