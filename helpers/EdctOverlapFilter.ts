import fs from 'fs';
import path from 'path';
import yaml from 'js-yaml';
import type { Logger } from 'winston';
import type { DashboardRow } from '../services/AggregationEngine';

/**
 * Drops EDCT rows for indicators this engine already computes from RADET
 * (the BRIDGE indicators), so the dashboard does not double-count them.
 */

/** Lower-case, drop a trailing "(CODE)" suffix, and strip everything but letters/digits. */
export function normaliseIndicatorName(name: string): string {
  return name
    .trim()
    .replace(/\s*\([A-Za-z0-9_ ]+\)\s*\.?\s*$/, '')
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '');
}

export function loadEdctBlockedNames(configDir: string): Set<string> {
  const blocked = new Set<string>();

  const indicatorsPath = path.join(configDir, 'indicators.yaml');
  if (fs.existsSync(indicatorsPath)) {
    const cfg = yaml.load(fs.readFileSync(indicatorsPath, 'utf8')) as {
      indicators?: Array<{ outputName?: string }>;
    };
    for (const ind of cfg?.indicators ?? []) {
      if (ind.outputName) blocked.add(normaliseIndicatorName(ind.outputName));
    }
  }

  const blocklistPath = path.join(configDir, 'edctBlocklist.yaml');
  if (fs.existsSync(blocklistPath)) {
    const cfg = yaml.load(fs.readFileSync(blocklistPath, 'utf8')) as { blockedSections?: string[] };
    for (const name of cfg?.blockedSections ?? []) blocked.add(normaliseIndicatorName(name));
  }

  return blocked;
}

export function filterEdctOverlaps(rows: DashboardRow[], blocked: Set<string>, logger: Logger): DashboardRow[] {
  if (blocked.size === 0) return rows;
  const dropped = new Map<string, { rows: number; value: number }>();
  const kept = rows.filter(row => {
    if (!blocked.has(normaliseIndicatorName(String(row.Indicator ?? '')))) return true;
    const entry = dropped.get(row.Indicator) ?? { rows: 0, value: 0 };
    entry.rows += 1;
    entry.value += Number(row.Value) || 0;
    dropped.set(row.Indicator, entry);
    return false;
  });

  if (dropped.size > 0) {
    logger.info(`  EDCT rows blocked (indicator sourced from RADET): ${rows.length - kept.length}`);
    for (const [name, { rows: n, value }] of dropped) {
      logger.info(`    - ${name}  [rows=${n}, value=${value}]`);
    }
  }
  return kept;
}
