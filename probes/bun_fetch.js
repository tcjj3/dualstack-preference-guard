const url = process.argv[2] || 'https://ip.sb';
try {
  const r = await fetch(url, {signal: AbortSignal.timeout(8000)});
  const t = (await r.text()).trim().split(/\s+/)[0] || '';
  console.log(t);
} catch (e) { console.error(e?.code || e?.name || e?.message || String(e)); process.exitCode = 2; }
