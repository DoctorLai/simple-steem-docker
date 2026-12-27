// Runs the unit tests, and measures which lines, functions and branches of run.sh they execute.
//
// Bash has no coverage tool of its own. This script makes Bash log the line number of each command
// (set -x) and looks the lines up in the parsed source. A branch is an arm of an "if" or "case".
// Istanbul creates the reports, because the coverage comment on pull requests needs its format.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import libCoverage from 'istanbul-lib-coverage';
import libReport from 'istanbul-lib-report';
import reports from 'istanbul-reports';
import { forEachChild, parse } from 'unbash';

// The minimum in percent. The comment on pull requests reads these numbers from this file as well.
const thresholds = { lines: 80, statements: 80, functions: 80, branches: 80 };

const root = path.resolve(import.meta.dirname, '..');
const script = path.join(root, 'run.sh');

/** Runs the tests, and returns how often Bash executed a command on each line of run.sh. */
function traceTests() {
  const directory = mkdtempSync(path.join(tmpdir(), 'run-sh-coverage-'));
  const hook = path.join(directory, 'hook.bash');
  const trace = path.join(directory, 'trace');
  try {
    writeFileSync(trace, '');
    // Every Bash process executes the file in BASH_ENV first.
    writeFileSync(
      hook,
      `if [[ "$0" == */run.sh ]]; then exec {BASH_XTRACEFD}>>'${trace}'; PS4='+|$LINENO|'; set -x; fi\n`,
    );
    const { status } = spawnSync('npm', ['test'], {
      cwd: root,
      env: { ...process.env, BASH_ENV: hook },
      stdio: 'inherit',
    });
    if (status !== 0) throw new Error('The tests failed, so their coverage is not measured.');
    const hits = new Map();
    for (const [, line] of readFileSync(trace, 'utf8').matchAll(/^\++\|(\d+)\|/gm)) {
      hits.set(Number(line), (hits.get(Number(line)) ?? 0) + 1);
    }
    return hits;
  } finally {
    rmSync(directory, { recursive: true });
  }
}

/** Finds the lines with commands, the functions and the branches of a Bash script. */
function analyze(source) {
  const lineStarts = [0, ...Array.from(source.matchAll(/\n/g), ({ index }) => index + 1)];
  const position = (offset) => {
    const line = lineStarts.findLastIndex((start) => start <= offset);
    return { line: line + 1, column: offset - lineStarts[line] };
  };
  const location = ({ pos, end }) => ({ start: position(pos), end: position(end) });

  const commands = new Map(); // by the line on which they start
  const functions = [];
  const branches = [];
  const addCommand = (loc) => {
    const known = commands.get(loc.start.line);
    if (!known || known.end.line < loc.end.line) commands.set(loc.start.line, loc);
  };
  const addBranch = (type, node, bodies) => {
    // Bash does not log anything for an empty arm.
    const arms = bodies.filter((body) => body?.commands.length).map(location);
    if (arms.length) branches.push({ type, loc: location(node), arms });
  };
  const visit = (node) => {
    switch (node.type) {
      case 'Command':
      case 'TestCommand':
      case 'ArithmeticCommand':
        addCommand(location(node));
        break;
      case 'For':
        addCommand({ start: position(node.pos), end: position(node.pos) });
        break;
      case 'Case':
        addCommand({ start: position(node.pos), end: position(node.pos) });
        addBranch(
          'switch',
          node,
          node.items.map((item) => item.body),
        );
        break;
      case 'If':
        addBranch('if', node, [node.then, ...node.elif.map((elif) => elif.then), node.else]);
        break;
      case 'Function':
        functions.push({
          name: node.name.value,
          loc: location(node.body),
          decl: location(node.name),
        });
        break;
    }
    forEachChild(node, visit);
  };
  const script = parse(source);
  if (script.errors?.length) throw new Error(`Cannot parse run.sh: ${script.errors[0].message}`);
  visit(script);
  return { commands: [...commands.values()], functions, branches };
}

/** Combines the source and the trace into Istanbul's data for one file. */
function createFileCoverage(source, hits) {
  const { commands, functions, branches } = analyze(source);
  // Bash logs the first or the last line of a command, depending on its version.
  const counts = new Map(commands.map((command) => [command, 0]));
  const byLine = commands.toSorted((a, b) => b.start.line - a.start.line);
  for (const [line, count] of hits) {
    const command = byLine.find(({ start, end }) => start.line <= line && line <= end.line);
    if (command) counts.set(command, counts.get(command) + count);
  }
  const countOfFirstCommand = ({ start, end }) =>
    counts.get(
      byLine.findLast(
        (command) => start.line <= command.start.line && command.end.line <= end.line,
      ),
    ) ?? 0;

  const byIndex = (values) => Object.fromEntries(values.map((value, index) => [index, value]));
  return {
    path: script,
    statementMap: byIndex(commands),
    s: byIndex([...counts.values()]),
    fnMap: byIndex(functions.map((fn) => ({ ...fn, line: fn.loc.start.line }))),
    f: byIndex(functions.map((fn) => countOfFirstCommand(fn.loc))),
    branchMap: byIndex(
      branches.map(({ type, loc, arms }) => ({ type, loc, line: loc.start.line, locations: arms })),
    ),
    b: byIndex(branches.map(({ arms }) => arms.map(countOfFirstCommand))),
  };
}

const hits = traceTests();
const coverageMap = libCoverage.createCoverageMap({
  [script]: createFileCoverage(readFileSync(script, 'utf8'), hits),
});
const context = libReport.createContext({ dir: path.join(root, 'coverage'), coverageMap });
for (const name of ['text', 'json-summary', 'json']) reports.create(name).execute(context);

const summary = coverageMap.getCoverageSummary();
for (const [metric, minimum] of Object.entries(thresholds)) {
  const { pct } = summary[metric];
  if (pct < minimum) {
    console.error(`ERROR: ${pct}% of the ${metric} are covered, but the minimum is ${minimum}%.`);
    process.exitCode = 1;
  }
}
