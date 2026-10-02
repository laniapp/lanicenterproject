import PDFDocument from 'pdfkit';
import type { AuditFinding } from './securityAuditService.js';

export function buildSecurityScanPdf(scan: {
  id: string;
  type: string;
  target: string;
  score: number;
  findings: AuditFinding[];
  createdAt: Date | string;
}): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({ margin: 48, size: 'A4' });
    const chunks: Buffer[] = [];
    doc.on('data', (c) => chunks.push(c));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);

    doc.fontSize(18).text('Lani Center Security Audit', { underline: true });
    doc.moveDown(0.5);
    doc.fontSize(11);
    doc.text(`Scan ID: ${scan.id}`);
    doc.text(`Type: ${scan.type}`);
    doc.text(`Target: ${scan.target}`);
    doc.text(`Score: ${scan.score}/100`);
    doc.text(`Created: ${new Date(scan.createdAt).toISOString()}`);
    doc.moveDown();
    doc.fontSize(14).text('Findings', { underline: true });
    doc.moveDown(0.4);
    doc.fontSize(9);

    const list = Array.isArray(scan.findings) ? scan.findings : [];
    if (!list.length) {
      doc.text('No findings.');
    } else {
      for (const f of list) {
        doc.font('Helvetica-Bold').text(`[${f.severity}] ${f.title}`);
        doc.font('Helvetica').text(`${f.category} — ${f.detail || ''}`);
        if (f.remediation) doc.text(`Remediation: ${f.remediation}`);
        doc.moveDown(0.35);
      }
    }

    doc.end();
  });
}
