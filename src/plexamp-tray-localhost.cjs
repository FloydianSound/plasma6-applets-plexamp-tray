// Preload shim for plexamp-headless: forces HTTP server port 32500 to bind
// strictly to 127.0.0.1 (or PLEXAMP_BIND_HOST) so the local UI is not exposed
// on the LAN unless explicitly configured.
const net = require('net');

const PORT = Number(process.env.PLEXAMP_HTTP_PORT || 32500);
const HOST = process.env.PLEXAMP_BIND_HOST || '127.0.0.1';

if (HOST && HOST !== '0.0.0.0' && HOST !== '::') {
  const origListen = net.Server.prototype.listen;
  net.Server.prototype.listen = function patchedListen(...args) {
    if (args.length > 0) {
      const first = args[0];
      if (typeof first === 'object' && first !== null && !Array.isArray(first)) {
        if (Number(first.port) === PORT) {
          args[0] = Object.assign({}, first, { host: HOST });
        }
      } else if (Number(first) === PORT) {
        if (typeof args[1] === 'string') {
          args[1] = HOST;
        } else {
          args.splice(1, 0, HOST);
        }
      }
    }
    return origListen.apply(this, args);
  };
}
