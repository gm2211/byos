import { builtinModules } from 'node:module';
import js from '@eslint/js';
import reactHooks from 'eslint-plugin-react-hooks';
import globals from 'globals';
import tseslint from 'typescript-eslint';

// --- Project rules -----------------------------------------------------------
// Fixtures and tests for these rules live in lint/. ESLint replaces (does not merge) a
// rule's options when two blocks match the same file, so overlaps are combined below.

const NODE_REQUIREMENT = 'Requirement "Browser packages never import Node built-ins"';
const STORAGE_REQUIREMENT = 'Requirement "Local runtimes keep tokens out of browser storage"';
const PALETTE_REQUIREMENT = 'Requirement "Command palette stays provider-free"';

const TESTS = ['**/*.test.ts', '**/*.test.tsx'];
const BROWSER_SOURCES = '{core,commands,providers,browser-tls,codex,react}';
const LOCAL_RUNTIMES = '{chatgpt-local,claude-local,grok-local,gemini-local,mlx-local}';

const builtins = builtinModules.filter((name) => !name.startsWith('_') && !name.startsWith('node:'));
const nodeSpecifier = `^(node:.*|(${builtins.join('|').replaceAll('/', '\\u002F')}))$`;
// @byos/commands may import itself, never core or a provider package.
const providerSpecifier = '^@byos\\u002F(?!commands($|\\u002F))';

const nodeImports = { regex: nodeSpecifier, message: NODE_REQUIREMENT };
const providerImports = { regex: providerSpecifier, message: PALETTE_REQUIREMENT };

// import(), require() and `export ... from` escapes that no-restricted-imports misses.
const dynamicImports = (specifier, message) => [
  { selector: `ImportExpression[source.value=/${specifier}/]`, message },
  { selector: `CallExpression[callee.name='require'][arguments.0.value=/${specifier}/]`, message },
];

const BROWSER_STORES = ['localStorage', 'sessionStorage', 'indexedDB'];
const storeName = `/^(${BROWSER_STORES.join('|')})$/`;
const globalObject = '/^(window|globalThis|self)$/';

const projectRules = [
  {
    files: ['packages/commands/src/**/*.{ts,tsx}'],
    rules: {
      'no-restricted-imports': ['error', { patterns: [providerImports] }],
      'no-restricted-syntax': ['error', ...dynamicImports(providerSpecifier, PALETTE_REQUIREMENT)],
    },
  },
  {
    files: [`packages/${BROWSER_SOURCES}/src/**/*.{ts,tsx}`],
    ignores: TESTS,
    rules: {
      'no-restricted-imports': ['error', { patterns: [nodeImports] }],
      'no-restricted-syntax': ['error', ...dynamicImports(nodeSpecifier, NODE_REQUIREMENT)],
    },
  },
  {
    files: ['packages/commands/src/**/*.{ts,tsx}'],
    ignores: TESTS,
    rules: {
      'no-restricted-imports': ['error', { patterns: [nodeImports, providerImports] }],
      'no-restricted-syntax': [
        'error',
        ...dynamicImports(nodeSpecifier, NODE_REQUIREMENT),
        ...dynamicImports(providerSpecifier, PALETTE_REQUIREMENT),
      ],
    },
  },
  {
    files: [`packages/${LOCAL_RUNTIMES}/src/**/*.{ts,tsx}`],
    ignores: TESTS,
    rules: {
      'no-restricted-globals': ['error', ...BROWSER_STORES.map((name) => ({ name, message: STORAGE_REQUIREMENT }))],
      'no-restricted-syntax': [
        'error',
        { selector: `MemberExpression[object.name=${globalObject}][property.name=${storeName}]`, message: STORAGE_REQUIREMENT },
        { selector: `MemberExpression[object.name=${globalObject}][property.value=${storeName}]`, message: STORAGE_REQUIREMENT },
        { selector: `VariableDeclarator[init.name=${globalObject}] > ObjectPattern > Property[key.name=${storeName}]`, message: STORAGE_REQUIREMENT },
      ],
    },
  },
];

export default tseslint.config(
  {
    ignores: [
      '**/dist/**',
      '**/node_modules/**',
      '**/.build/**',
      '**/target/**',
      'packages/browser-tls/engine/**', // generated wasm-bindgen output
      '.specify/**',
      '.ael/.gen/**',
      'formal/**', // managed by Specify
      'reports/**',
      'lint/fixtures/**', // fail on purpose; lint/project-rules.test.mjs runs them
    ],
  },
  js.configs.recommended,
  tseslint.configs.recommended,
  { languageOptions: { globals: { ...globals.browser, ...globals.node } } },
  {
    rules: {
      // Token, URL and header validators reject control characters on purpose.
      'no-control-regex': 'off',
      // Errors deliberately drop `cause`: raw provider errors can carry tokens or payloads and
      // must not reach consumers or diagnostics (AGENTS.md).
      'preserve-caught-error': 'off',
      // A leading underscore marks a binding that is unused on purpose.
      '@typescript-eslint/no-unused-vars': [
        'error',
        { argsIgnorePattern: '^_', varsIgnorePattern: '^_', ignoreRestSiblings: true },
      ],
    },
  },
  {
    files: TESTS,
    rules: {
      // Fake sockets and TLS engines hand their instance to the test.
      '@typescript-eslint/no-this-alias': 'off',
      // Fake streams that only throw are still async generators.
      'require-yield': 'off',
    },
  },
  {
    files: ['packages/react/src/**/*.{ts,tsx}', 'examples/**/*.tsx'],
    plugins: { 'react-hooks': reactHooks },
    rules: { 'react-hooks/rules-of-hooks': 'error', 'react-hooks/exhaustive-deps': 'error' },
  },
  ...projectRules,
);
