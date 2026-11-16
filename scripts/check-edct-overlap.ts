// Read-only check: fetch EDCT rows and show which ones the RADET-overlap filter blocks.
// Usage: npx ts-node scripts/check-edct-overlap.ts [YYYY-MM-DD start] [YYYY-MM-DD end]
import 'dotenv/config';
import path from 'path';
import dayjs from 'dayjs';
import winston from 'winston';
import { EdctService } from '../services/EdctService';
import { filterEdctOverlaps, loadEdctBlockedNames } from '../helpers/EdctOverlapFilter';

async function main(): Promise<void> {
  const logger = winston.createLogger({ level: 'info', format: winston.format.simple(), transports: [new winston.transports.Console()] });
  const conn = process.env['POSTGRES_CONNECTION_STRING'];
  if (!conn) throw new Error('POSTGRES_CONNECTION_STRING not set');
  const start = dayjs(process.argv[2] ?? dayjs().format('YYYY-MM-DD')).startOf('day');
  const end = dayjs(process.argv[3] ?? dayjs().format('YYYY-MM-DD')).endOf('day');
  const root = path.resolve(__dirname, '..');
  const rows = await new EdctService(conn, logger).fetchDashboardRows(path.join(root, 'scripts', 'edct_query.sql'), { start, end });
  const kept = filterEdctOverlaps(rows, loadEdctBlockedNames(path.join(root, 'config')), logger);
  const watch = /hiv|viral load|tpt|tb patients|patients initiated|art /i;
  const remaining = new Map<string, number>();
  for (const r of kept) if (watch.test(r.Indicator)) remaining.set(r.Indicator, (remaining.get(r.Indicator) ?? 0) + (Number(r.Value) || 0));
  console.log(`\nEDCT rows: ${rows.length} fetched, ${kept.length} kept, ${rows.length - kept.length} blocked`);
  console.log('HIV/TB-related EDCT indicators still KEPT (not RADET bridge indicators):');
  for (const [k, v] of remaining) console.log(`  value=${v}  ${k}`);
}
main().catch(e => { console.error(e); process.exitCode = 1; });
