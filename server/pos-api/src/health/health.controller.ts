import { Controller, Get } from '@nestjs/common';
import { DatabaseService } from '../common/database.service';

@Controller('health')
export class HealthController {
  constructor(private readonly db: DatabaseService) {}

  @Get()
  async health() {
    let dbOk = false;
    try {
      await this.db.query('SELECT 1');
      dbOk = true;
    } catch {
      dbOk = false;
    }
    return {
      status: dbOk ? 'ok' : 'degraded',
      service: 'lanicenter-pos-api',
      publicUrl: 'https://api.lanicenter.com/api/pos',
      db: dbOk,
      time: new Date().toISOString(),
    };
  }
}
