/**
 * Shared branded HTML 404 (Ocean L mark) for all non-API host surfaces.
 */
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));
const templateCandidates = [
  path.join(here, '../../site-pages/lani-404.html'),
  path.join(here, '../../public/errors/lani-404.html'),
];

let cached = '';

function loadTemplate() {
  if (cached) return cached;
  for (const file of templateCandidates) {
    try {
      cached = fs.readFileSync(file, 'utf8');
      return cached;
    } catch {
      /* try the next copy */
    }
  }
  throw new Error('missing 404 template');
}

export type Lani404Opts = {
  blurb: string;
  ctaHref: string;
  ctaLabel: string;
};

export function renderLani404(opts: Lani404Opts): string {
  try {
    return loadTemplate()
      .replaceAll('{{BLURB}}', opts.blurb)
      .replaceAll('{{CTA_HREF}}', opts.ctaHref)
      .replaceAll('{{CTA_LABEL}}', opts.ctaLabel);
  } catch {
    // Never crash the request if the template asset is missing on disk.
    const blurb = opts.blurb.replace(/</g, '&lt;');
    const href = opts.ctaHref.replace(/"/g, '');
    const label = opts.ctaLabel.replace(/</g, '&lt;');
    return `<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/><title>That link looks broken</title></head>
<body style="font-family:system-ui;padding:2rem;max-width:28rem;margin:auto;line-height:1.5">
<h1>That link looks broken</h1>
<p>${blurb}</p>
<p><a href="${href}">${label}</a></p>
</body></html>`;
  }
}

/** Defaults per hostRole from hostSurfaceGate. */
export function lani404ForHostRole(role: string | undefined): Lani404Opts {
  switch (role) {
    case 'docs':
      return {
        blurb: 'This page isn’t in the docs.',
        ctaHref: '/',
        ctaLabel: 'Open docs',
      };
    case 'app':
      return {
        blurb: 'This page is not on Lani.',
        ctaHref: '/',
        ctaLabel: 'Go home',
      };
    case 'download':
      return {
        blurb: 'This page isn’t on the download host.',
        ctaHref: '/',
        ctaLabel: 'Go to downloads',
      };
    case 'staff':
      return {
        blurb: 'This page doesn’t exist on the staff console.',
        ctaHref: 'https://download.lanicenter.com/',
        ctaLabel: 'Go to downloads',
      };
    case 'sellers':
      return {
        blurb: 'This page isn’t available here.',
        ctaHref: 'https://download.lanicenter.com/',
        ctaLabel: 'Go to downloads',
      };
    default:
      return {
        blurb: 'This page isn’t available.',
        ctaHref: '/',
        ctaLabel: 'Go home',
      };
  }
}
