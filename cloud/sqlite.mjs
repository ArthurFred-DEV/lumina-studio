// Test adapter. Nothing from this module goes into the Worker.
import {DatabaseSync} from 'node:sqlite';
import {readFileSync,readdirSync} from 'node:fs';

export function localDb() {
  const db = new DatabaseSync(':memory:');
  const directory = new URL('./drizzle/',import.meta.url);
  db.exec('PRAGMA foreign_keys=ON');
  for (const name of readdirSync(directory).filter(n => n.endsWith('.sql')).sort()) {
    db.exec(readFileSync(new URL(name,directory),'utf8'));
  }
  return {
    prepare(sql) {
      return {bind: (...values) => () => {
        const stmt = db.prepare(sql);
        return sql.startsWith('SELECT') ? {results:stmt.all(...values)} : {meta:stmt.run(...values)};
      }};
    },
    async batch(queries) {
      db.exec('BEGIN');
      try {
        const result = queries.map(query => query());
        db.exec('COMMIT');
        return result;
      } catch (err) {
        db.exec('ROLLBACK');
        throw err;
      }
    }
  };
}
