import fs from 'fs';
import os from 'os';
import path from 'path';
import yaml from 'js-yaml';
import winston from 'winston';
import { AggregationEngine, DashboardRow, IndicatorsConfig } from '../services/AggregationEngine';
import { OutputWriter } from '../services/OutputWriter';
import { DateModeConfig } from '../helpers/DateHelper';

const workspace = path.resolve(__dirname, '..');
const inputDir = path.join(workspace, 'input');
const configDir = path.join(workspace, 'config');
const outputDir = process.env['BRIDGE_OUTPUT_DIR']
  ? path.resolve(process.env['BRIDGE_OUTPUT_DIR'])
  : path.join(workspace, 'outputs', 'bridge-current-radet');
const reportDateArg = process.argv[2];

function findWorkbook(): { filePath: string; reportDate: string } {
  const files = fs.readdirSync(inputDir)
    .filter(name => /Combined_RADET.*\.xlsx$/i.test(name))
    .map(name => ({ name, mtime: fs.statSync(path.join(inputDir, name)).mtimeMs }))
    .sort((a, b) => b.mtime - a.mtime);
  if (files.length === 0) throw new Error(`No Combined_RADET workbook found in ${inputDir}`);

  const filePath = path.join(inputDir, files[0].name);
  const reportDate = reportDateArg ?? files[0].name.match(/\d{4}-\d{2}-\d{2}/)?.[0];
  if (!reportDate) throw new Error('Pass report date as YYYY-MM-DD or use a dated workbook filename.');
  return { filePath, reportDate };
}

async function main(): Promise<void> {
  const { filePath: workbookPath, reportDate } = findWorkbook();
  const originalConfig = yaml.load(fs.readFileSync(path.join(configDir, 'indicators.yaml'), 'utf8')) as IndicatorsConfig;
  // BRIDGE_ONLY=NAME1,NAME2 restricts the run to specific bridge indicators
  const only = (process.env['BRIDGE_ONLY'] ?? '').split(',').map(s => s.trim()).filter(Boolean);
  const bridgeIndicators = originalConfig.indicators.filter(indicator =>
    Boolean(indicator.outputName) && (only.length === 0 || only.includes(indicator.name)));
  if (bridgeIndicators.length === 0) throw new Error('No BRIDGE indicators with outputName were found.');

  const isolatedConfigDir = fs.mkdtempSync(path.join(os.tmpdir(), 'radet-bridge-config-'));
  const configFiles = [
    'ageBands.yaml',
    'categoryRanks.yaml',
    'mappings.yaml',
    'orgUnits.yaml',
    'sheetHeaders.yaml',
    'datim-cache.json',
    'compound-suffix-cache.json',
  ];

  try {
    for (const fileName of configFiles) {
      // Optional override, e.g. when the workbook layout differs from config/sheetHeaders.yaml
      const source = fileName === 'sheetHeaders.yaml' && process.env['SHEET_HEADERS_FILE']
        ? path.resolve(process.env['SHEET_HEADERS_FILE'])
        : path.join(configDir, fileName);
      if (fs.existsSync(source)) fs.copyFileSync(source, path.join(isolatedConfigDir, fileName));
    }

    const isolatedConfig: IndicatorsConfig = {
      indicators: bridgeIndicators,
      formulaIndicators: [],
    };
    fs.writeFileSync(
      path.join(isolatedConfigDir, 'indicators.yaml'),
      yaml.dump(isolatedConfig, { lineWidth: -1 }),
      'utf8',
    );

    const logger = winston.createLogger({
      level: 'info',
      format: winston.format.simple(),
      transports: [new winston.transports.Console()],
    });
    const dateModeConfig: DateModeConfig = {
      mode: 'CUSTOM',
      referenceDate: reportDate,
      // BRIDGE_START=YYYY-MM-DD widens daily (dateMode) indicators to a range ending on reportDate
      customStart: process.env['BRIDGE_START'] ?? reportDate,
      customEnd: reportDate,
    };
    const engine = new AggregationEngine({
      workbookPath,
      configDir: isolatedConfigDir,
      dateModeConfig,
      logger,
    });

    await engine.init();
    const rows: DashboardRow[] = [];
    const stats = await engine.process(row => rows.push(row));
    const writer = new OutputWriter({ outputDir, logger });
    const written = await writer.writeDashboard(rows);

    console.log(JSON.stringify({
      workbookPath,
      reportDate,
      bridgeIndicators: bridgeIndicators.map(indicator => indicator.name),
      stats,
      outputCsv: written.csv,
      outputXlsx: written.xlsx,
      rowsByIndicator: Object.fromEntries(
        bridgeIndicators.map(indicator => [
          indicator.name,
          rows.filter(row => row.Indicator === indicator.outputName).length,
        ]),
      ),
    }, null, 2));
  } finally {
    fs.rmSync(isolatedConfigDir, { recursive: true, force: true });
  }
}

main().catch(error => {
  console.error(error instanceof Error ? error.stack : String(error));
  process.exitCode = 1;
});
