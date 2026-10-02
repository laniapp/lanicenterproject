import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import * as path from 'path';
import { CommonModule } from './common/common.module';
import { HealthModule } from './health/health.module';
import { AuthModule } from './auth/auth.module';
import { SyncModule } from './sync/sync.module';
import { DevicesModule } from './devices/devices.module';
import { ImagesModule } from './images/images.module';
import { AdminModule } from './admin/admin.module';
import { RootModule } from './root/root.module';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      // Prefer deploy/.env (Node.js host), then server/.env
      envFilePath: [
        path.join(process.cwd(), 'deploy', '.env'),
        path.join(process.cwd(), '.env'),
      ],
    }),
    CommonModule,
    HealthModule,
    AuthModule,
    SyncModule,
    DevicesModule,
    ImagesModule,
    AdminModule,
    RootModule,
  ],
})
export class AppModule {}
