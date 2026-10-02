import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import { AppModule } from './app.module';
import { DatabaseService } from './common/database.service';
import { localhostOnlyMiddleware } from './common/localhost-only.middleware';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  app.use(localhostOnlyMiddleware);
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
  app.enableCors({
    origin: true,
    credentials: true,
  });

  const db = app.get(DatabaseService);
  await db.init();
  await db.runMigrations();
  await db.ensureDefaultAdmin();

  const port = Number(process.env.PORT || 3000);
  await app.listen(port, '127.0.0.1');
  // eslint-disable-next-line no-console
  console.log(`Lani Center POS API listening on :${port}`);
}

bootstrap();
