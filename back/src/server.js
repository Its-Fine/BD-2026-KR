import { app } from './app.js';
import { closeDatabasePool, getDatabasePool } from './config/database.js';
import { env } from './config/env.js';

let server;
let shutdownStarted = false;

async function startServer() {
  const pool = await getDatabasePool();
  const deactivate = () => pool.request().execute('dbo.P_ДЕАКТИВИРОВАТЬ_КЛИЕНТОВ');
  await deactivate();
  setInterval(() => deactivate().catch(error => console.error('Проверка активности', error.code)),
    24 * 60 * 60 * 1000).unref();

  // Учебный API доступен только на этом компьютере.
  server = app.listen(env.port, env.apiHost, () => {
    console.log(`STO backend is running at http://${env.apiHost}:${env.port}`);
    console.log(`Database connection: ${env.database.host}:${env.database.port}/${env.database.name}`);
  });
}

async function shutdown(signal) {
  if (shutdownStarted) {
    return;
  }

  shutdownStarted = true;
  console.log(`${signal} received. Shutting down...`);

  if (server) {
    await new Promise((resolve, reject) => {
      server.close((error) => (error ? reject(error) : resolve()));
    });
  }

  await closeDatabasePool();
}

process.on('SIGINT', () => {
  shutdown('SIGINT')
    .then(() => process.exit(0))
    .catch((error) => {
      console.error('Shutdown error:', error);
      process.exit(1);
    });
});

process.on('SIGTERM', () => {
  shutdown('SIGTERM')
    .then(() => process.exit(0))
    .catch((error) => {
      console.error('Shutdown error:', error);
      process.exit(1);
    });
});

startServer().catch((error) => {
  console.error('Failed to start STO backend:', error);
  process.exit(1);
});
