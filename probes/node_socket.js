const net = require('node:net');
const host = process.argv[2] || 'ip.sb';
const port = Number(process.argv[3] || 443);
const s = net.createConnection({host, port});
s.setTimeout(8000);
s.once('connect', () => { console.log(s.remoteAddress || ''); s.destroy(); });
s.once('timeout', () => { console.error('timeout'); s.destroy(); process.exitCode = 2; });
s.once('error', e => { console.error(e.code || e.message); process.exitCode = 2; });
