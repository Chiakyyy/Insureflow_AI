import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const rootDir = path.resolve(import.meta.dirname, '..');

// Recursively collects file paths under a directory excluding build caches.
function walkFiles(dirPath, collected = []) {
  if (!fs.existsSync(dirPath)) return collected;
  const entries = fs.readdirSync(dirPath, { withFileTypes: true });
  for (const entry of entries) {
    if (
      entry.name === 'node_modules' ||
      entry.name === 'build' ||
      entry.name === '.dart_tool' ||
      entry.name === 'dist' ||
      entry.name === '.git'
    ) {
      continue;
    }
    const fullPath = path.join(dirPath, entry.name);
    if (entry.isDirectory()) {
      walkFiles(fullPath, collected);
    } else {
      collected.push(fullPath);
    }
  }
  return collected;
}

// Verifies no server secrets or hardcoded jwts exist in client surfaces.
function checkClientSecrets() {
  const forbiddenPatterns = [
    'SUPABASE_SERVICE_ROLE_KEY',
    'service_role',
    'CLOUDFLARE_API_TOKEN',
    'CLOUDFLARE_ACCOUNT_ID',
    /eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/,
  ];

  const targets = [
    ...walkFiles(path.join(rootDir, 'mobile', 'lib')),
    ...walkFiles(path.join(rootDir, 'web', 'src')),
    path.join(rootDir, 'mobile', 'env.example.json'),
    path.join(rootDir, 'web', '.env.example'),
    path.join(rootDir, 'codemagic.yaml'),
  ];

  for (const filePath of targets) {
    if (!fs.existsSync(filePath)) continue;
    const content = fs.readFileSync(filePath, 'utf8');
    for (const pattern of forbiddenPatterns) {
      const matched =
        typeof pattern === 'string'
          ? content.includes(pattern)
          : pattern.test(content);
      assert.equal(
        matched,
        false,
        `Forbidden secret pattern (${pattern}) found in ${filePath}`,
      );
    }
  }
  console.log('PASS: Zero client secret leaks detected.');
}

// Verifies root gitignore excludes secrets, keystores, and build outputs.
function checkGitignoreHygiene() {
  const gitignorePath = path.join(rootDir, '.gitignore');
  assert.ok(fs.existsSync(gitignorePath), '.gitignore must exist');
  const content = fs.readFileSync(gitignorePath, 'utf8');

  const requiredEntries = [
    '**/.env',
    '**/.env.*',
    '*.jks',
    '*.keystore',
    'key.properties',
    'mobile/build/',
    'mobile/.dart_tool/',
    'web/dist/',
    '**/node_modules/',
  ];

  for (const entry of requiredEntries) {
    assert.ok(
      content.includes(entry),
      `.gitignore missing required rule: ${entry}`,
    );
  }
  console.log('PASS: .gitignore hygiene verified.');
}

// Verifies row-level security is enabled on every domain table.
function checkDatabaseRlsCoverage() {
  const migrationsDir = path.join(rootDir, 'supabase', 'migrations');
  const sqlFiles = walkFiles(migrationsDir).filter((f) => f.endsWith('.sql'));
  const combinedSql = sqlFiles
    .map((f) => fs.readFileSync(f, 'utf8').toLowerCase())
    .join('\n');

  const tables = [
    'profiles',
    'vehicles',
    'policies',
    'policy_documents',
    'claims',
    'claim_attachments',
    'claim_status_history',
    'claim_document_requests',
    'claim_internal_notes',
    'claim_expertises',
    'assistance_partners',
    'ai_usage_logs',
  ];

  for (const table of tables) {
    const rlsRegex = new RegExp(
      `alter\\s+table\\s+(?:public\\.)?${table}\\s+enable\\s+row\\s+level\\s+security`,
    );
    assert.ok(
      rlsRegex.test(combinedSql),
      `Missing ENABLE ROW LEVEL SECURITY for table: ${table}`,
    );
  }
  console.log('PASS: All 12 domain tables have RLS enabled.');
}

checkClientSecrets();
checkGitignoreHygiene();
checkDatabaseRlsCoverage();
console.log('ALL QA SECURITY AUDIT CHECKS PASSED.');
