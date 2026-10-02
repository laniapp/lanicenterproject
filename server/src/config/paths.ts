import path from 'path';
import fs from 'fs';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

function isServerRoot(dir: string): boolean {
  return (
    fs.existsSync(path.join(dir, 'package.json')) &&
    fs.existsSync(path.join(dir, 'public'))
  );
}

/** Prefer the directory that actually contains this running code. */
function discoverServerRoot(): string {
  // dist/config → server/  (or src/config → server/ under tsx)
  const fromModule = path.resolve(__dirname, '../..');
  if (isServerRoot(fromModule)) return fromModule;

  const fromEnv = String(process.env.LANICENTER_SERVER_ROOT || '').trim();
  if (fromEnv && isServerRoot(fromEnv)) return path.resolve(fromEnv);

  // Stable symlink written by load-paths.sh (survives moves for tools)
  const home = process.env.HOME || '';
  const link = path.join(
    process.env.XDG_DATA_HOME || path.join(home, '.local/share'),
    'lanicenter',
    'current-server'
  );
  try {
    if (fs.existsSync(link)) {
      const real = fs.realpathSync(link);
      if (isServerRoot(real)) return real;
    }
  } catch {
    /* ignore */
  }

  return fromModule;
}

function discoverProjectRoot(serverRoot: string): string {
  let dir = path.resolve(serverRoot);
  for (let i = 0; i < 6; i++) {
    const hasBuyer = fs.existsSync(path.join(dir, 'lanicenter'));
    const hasSupplier = fs.existsSync(path.join(dir, 'lanicenter_supplier'));
    if (hasBuyer && hasSupplier) return dir;
    const parent = path.dirname(dir);
    if (parent === dir) break;
    dir = parent;
  }
  if (serverRoot.replace(/\\/g, '/').endsWith('/lanicenter_supplier/server')) {
    return path.resolve(serverRoot, '../..');
  }
  return path.resolve(serverRoot, '..');
}

const serverRoot = discoverServerRoot();
const projectRoot = discoverProjectRoot(serverRoot);

/** Writable media + release binaries — outside git on Linux (`/var/lib/lanicenter`). */
function discoverDataRoot(serverRootPath: string): string {
  const env = String(process.env.LANI_DATA_ROOT || '').trim();
  if (env) return path.resolve(env);
  return path.join(serverRootPath, 'public');
}

const dataRoot = discoverDataRoot(serverRoot);

/**
 * Absolute filesystem roots — discovered from this process location.
 * Moving the folder and restarting is enough; no manual path edits.
 */
export const PATHS = {
  PROJECT_ROOT: projectRoot,
  SERVER_ROOT: serverRoot,
  DATA_ROOT: dataRoot,
  PUBLIC_ROOT: path.join(serverRoot, 'public'),
  UPLOADS_ROOT: path.join(dataRoot, 'uploads'),
  RELEASES_ROOT: path.join(dataRoot, 'releases'),
  RELEASES_SITE: path.join(dataRoot, 'releases', 'site'),
  RELEASES_SELLER: path.join(dataRoot, 'releases', 'seller'),
  RELEASES_STAFF: path.join(dataRoot, 'releases', 'staff'),
  SELLER_PUBLIC: path.join(serverRoot, 'public', 'seller'),
  SITE_PUBLIC: path.join(serverRoot, 'public', 'site'),
  STAFF_PUBLIC: path.join(serverRoot, 'public', 'staff'),
  DOCS_PUBLIC: path.join(serverRoot, 'public', 'docs'),
  BUYER_APP: path.join(projectRoot, 'lanicenter'),
  SUPPLIER_APP: path.join(projectRoot, 'lanicenter_supplier'),
  ADMIN_APP: path.join(projectRoot, 'lanicenter_admin')
} as const;

// Keep process env aligned for child scripts / FCM relative paths.
process.env.LANICENTER_SERVER_ROOT = PATHS.SERVER_ROOT;
process.env.LANICENTER_PROJECT_ROOT = PATHS.PROJECT_ROOT;
process.env.LANI_DATA_ROOT = PATHS.DATA_ROOT;
