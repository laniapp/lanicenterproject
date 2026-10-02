import { Controller, Get } from '@nestjs/common';

/** Root health/info for direct :3000 probes (localhost only). */
@Controller()
export class RootController {
  @Get()
  root() {
    return {
      service: 'lanicenter-pos-api',
      status: 'ok',
      health: '/health',
      publicUrl: 'https://api.lanicenter.com/api/pos',
      note: 'Use api.lanicenter.com/api/pos from supplier POS cloud sync.',
    };
  }
}
