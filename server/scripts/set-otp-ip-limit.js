const { PrismaClient } = require('@prisma/client');
const p = new PrismaClient();
(async () => {
  await p.setting.upsert({
    where: { key: 'platform:otpDailyLimitIp' },
    create: { key: 'platform:otpDailyLimitIp', value: '80' },
    update: { value: '80' }
  });
  const row = await p.setting.findUnique({ where: { key: 'platform:otpDailyLimitIp' } });
  console.log('otpDailyLimitIp=', row && row.value);
  await p.$disconnect();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
