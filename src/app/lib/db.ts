import { Pool } from 'pg';

let pool: Pool;

const connectionString = process.env.DATABASE_URL || 'postgres://admin:secret@localhost:5432/duck_qc';

if (process.env.NODE_ENV === 'production') {
  pool = new Pool({
    connectionString,
  });
} else {
  // Prevent multiple pool instances during hot reloading in development
  if (!(global as any).pgPool) {
    (global as any).pgPool = new Pool({
      connectionString,
    });
  }
  pool = (global as any).pgPool;
}

export default pool;
