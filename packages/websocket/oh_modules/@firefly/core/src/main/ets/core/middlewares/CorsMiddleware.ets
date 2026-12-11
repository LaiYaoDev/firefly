import { HttpRequest, HttpResponse, NextFunction, CorsOptions } from '../Types';

const DEFAULT_METHODS: string[] = ['GET', 'HEAD', 'PUT', 'PATCH', 'POST', 'DELETE'];

export function corsMiddleware(options?: CorsOptions) {
  const opts: CorsOptions = options || {};
  const methods: string = (opts.methods || DEFAULT_METHODS).join(', ');

  return async (req: HttpRequest, res: HttpResponse, next: NextFunction): Promise<void> => {
    const origin: string = req.headers['origin'] || '';
    const allowOrigin: string | undefined = resolveOrigin(origin, opts.origin);

    if (allowOrigin !== undefined) {
      res.headers['Access-Control-Allow-Origin'] = allowOrigin;
    }

    if (opts.credentials) {
      res.headers['Access-Control-Allow-Credentials'] = 'true';
    }

    if (opts.exposedHeaders && opts.exposedHeaders.length > 0) {
      res.headers['Access-Control-Expose-Headers'] = opts.exposedHeaders.join(', ');
    }

    if (req.method === 'OPTIONS') {
      // Preflight request
      if (allowOrigin !== undefined) {
        res.headers['Access-Control-Allow-Origin'] = allowOrigin;
      }
      res.headers['Access-Control-Allow-Methods'] = methods;

      const requestedHeaders: string = req.headers['access-control-request-headers'] || '';
      if (requestedHeaders.length > 0) {
        res.headers['Access-Control-Allow-Headers'] = requestedHeaders;
      } else if (opts.allowedHeaders && opts.allowedHeaders.length > 0) {
        res.headers['Access-Control-Allow-Headers'] = opts.allowedHeaders.join(', ');
      }

      if (opts.maxAge !== undefined) {
        res.headers['Access-Control-Max-Age'] = String(opts.maxAge);
      }

      if (origin.length > 0) {
        res.headers['Vary'] = 'Origin';
      }

      res.statusCode = 204;
      return;
    }

    if (origin.length > 0) {
      res.headers['Vary'] = 'Origin';
    }

    await next();
  };
}

function resolveOrigin(origin: string, configuredOrigin?: string | string[] | boolean | ((origin: string) => boolean)): string | undefined {
  if (configuredOrigin === undefined || configuredOrigin === true) {
    return origin || '*';
  }
  if (configuredOrigin === false) {
    return undefined;
  }
  if (typeof configuredOrigin === 'string') {
    return configuredOrigin;
  }
  if (typeof configuredOrigin === 'function') {
    return configuredOrigin(origin) ? origin : undefined;
  }
  if (Array.isArray(configuredOrigin)) {
    for (let i = 0; i < configuredOrigin.length; i++) {
      if (configuredOrigin[i] === origin) {
        return origin;
      }
    }
    return undefined;
  }
  return undefined;
}
