const { PrismaClient } = require('@prisma/client');
const p = new PrismaClient();
(async () => {
  const rows = [
    ['platform:emailOtpDailyLimitIp', '80'],
    ['platform:emailOtpDailyLimitEmail', '12'],
    ['platform:emailOtpDailyLimitDevice', '10']
  ];
  for (const [key, value] of rows) {
    await p.setting.upsert({
      where: { key },
      create: { key, value },
      update: { value }
    });
    console.log(key, '=', value);
  }
  await p.$disconnect();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
