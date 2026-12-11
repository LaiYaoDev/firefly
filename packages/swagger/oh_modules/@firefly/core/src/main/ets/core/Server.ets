import { socket } from '@kit.NetworkKit';
import {
  Constructor,
  HttpRequest,
  HttpResponse,
  MiddlewareFunction,
  ExecutionContext,
  CanActivate,
  Interceptor,
  PipeTransform,
  ArgumentMetadata,
  StaticAssetsOptions,
  ParamHandler,
  ParamType,
  CallHandler,
  WebServerOptions,
} from './Types';
import { Container } from './Container';
import { Router } from './Router';
import { buildResponse, tryParseRequest, ParseResult, ParseOptions } from './HttpParser';
import { HttpException, ForbiddenException } from '../common/HttpException';
import { getModuleMetadata } from './Decorators';
import { Logger, LoggerContext } from '../common/Logger';
import { StaticAssets } from './StaticAssets';
import { corsMiddleware } from './middlewares/CorsMiddleware';
import { MetricsCollector } from './metrics/MetricsCollector';

export type UpgradeHandler = (req: HttpRequest, clientSocket: socket.TCPSocketConnection) => boolean | Promise<boolean>;
export type ShutdownHook = () => void;

interface SendOptions {
  data: ArrayBuffer;
}

interface MessageEvent {
  message: ArrayBuffer;
}

export class WebServer {
  private container: Container;
  private router: Router;
  private middlewares: MiddlewareFunction[];
  private server: socket.TCPSocketServer | null;
  private staticAssets: StaticAssets | undefined;
  private options: Required<WebServerOptions>;
  private clients: Set<socket.TCPSocketConnection>;
  private closed: boolean;
  private activeRequests: number;
  private requestQueue: Array<() => Promise<void>>;
  private metrics: MetricsCollector;
  private metricsEnabled: boolean;
  private upgradeHandlers: UpgradeHandler[];
  private shutdownHooks: ShutdownHook[];
  private providers: (Constructor | ESObject)[];

  constructor(module: Constructor, options?: WebServerOptions) {
    this.options = {
      port: options?.port ?? 8080,
      host: options?.host ?? '0.0.0.0',
      maxHeaderSize: options?.maxHeaderSize ?? 8 * 1024,
      maxBodySize: options?.maxBodySize ?? 1024 * 1024,
      maxRequestSize: options?.maxRequestSize ?? 2 * 1024 * 1024,
      keepAlive: options?.keepAlive ?? true,
      keepAliveTimeout: options?.keepAliveTimeout ?? 5000,
      readTimeout: options?.readTimeout ?? 30000,
      writeTimeout: options?.writeTimeout ?? 30000,
      requestTimeout: options?.requestTimeout ?? 30000,
      shutdownTimeout: options?.shutdownTimeout ?? 5000,
      maxConnections: options?.maxConnections ?? 1000,
      maxConcurrentRequests: options?.maxConcurrentRequests ?? 100,
      maxRequestQueueSize: options?.maxRequestQueueSize ?? 200,
      maxFileSize: options?.maxFileSize ?? 10 * 1024 * 1024,
      maxFilesCount: options?.maxFilesCount ?? 10,
      staticAssetsRootPath: options?.staticAssetsRootPath ?? '',
      staticAssetsOptions: options?.staticAssetsOptions ?? {},
      logger: options?.logger ?? {},
      cors: options?.cors ?? false,
      metricsEnabled: options?.metricsEnabled ?? true,
      metricsPath: options?.metricsPath ?? '/metrics',
    };
    if (this.options.logger) {
      Logger.configure(this.options.logger);
    }
    this.metrics = new MetricsCollector();
    this.metricsEnabled = this.options.metricsEnabled;
    this.container = new Container(module);
    this.router = new Router();
    this.middlewares = [];
    this.server = null;
    this.clients = new Set();
    this.closed = false;
    this.activeRequests = 0;
    this.requestQueue = [];
    this.upgradeHandlers = [];
    this.shutdownHooks = [];
    this.providers = [];

    const metadata = getModuleMetadata(module);
    const controllerClasses: Constructor[] = metadata ? (metadata.controllers || []) : [];
    for (let i = 0; i < controllerClasses.length; i++) {
      this.router.registerController(controllerClasses[i]);
    }

    const providers: (Constructor | ESObject)[] = metadata ? (metadata.providers || []) : [];
    this.providers = providers;

    if (this.options.staticAssetsRootPath && this.options.staticAssetsRootPath.length > 0) {
      this.useStaticAssets(this.options.staticAssetsRootPath, this.options.staticAssetsOptions);
    }
    if (this.options.cors !== undefined && this.options.cors !== false) {
      const corsOptions = typeof this.options.cors === 'boolean' ? undefined : this.options.cors;
      this.use(corsMiddleware(corsOptions));
    }
    this.setupMetrics();
  }

  addUpgradeHandler(handler: UpgradeHandler): void {
    this.upgradeHandlers.push(handler);
  }

  addShutdownHook(hook: ShutdownHook): void {
    this.shutdownHooks.push(hook);
  }

  getContainer(): Container {
    return this.container;
  }

  getProviders(): (Constructor | ESObject)[] {
    return this.providers;
  }

  getMetricsCollector(): MetricsCollector {
    return this.metrics;
  }

  isMetricsEnabled(): boolean {
    return this.metricsEnabled;
  }

  private setupMetrics(): void {
    if (!this.metricsEnabled) {
      return;
    }
    const path: string = this.options.metricsPath;
    this.middlewares.push(async (req, res, next) => {
      if (req.path === path) {
        res.statusCode = 200;
        res.headers['Content-Type'] = 'text/plain; charset=utf-8';
        res.body = this.metrics.render();
        return;
      }
      await next();
    });
  }

  use(middleware: MiddlewareFunction): void {
    this.middlewares.push(middleware as MiddlewareFunction);
  }

  useStaticAssets(rootPath: string, options?: Partial<StaticAssetsOptions>): void {
    this.staticAssets = new StaticAssets(rootPath, options);
  }

  async listen(port?: number, host?: string, callback?: () => void): Promise<void> {
    const listenPort: number = port ?? this.options.port;
    const listenHost: string = host ?? this.options.host;
    try {
      Logger.info('Server port: ' + listenPort);
      this.server = socket.constructTCPSocketServerInstance();
      await this.server.listen({ address: listenHost, port: listenPort });
      Logger.info('Server listening on http://' + listenHost + ':' + listenPort);
      Logger.info('Server register connect start');
      this.server.on('connect', (clientSocket: socket.TCPSocketConnection) => {
        if (this.closed) {
          try {
            clientSocket.close();
          } catch (e) {
            // already closed
          }
          return;
        }
        if (this.clients.size >= this.options.maxConnections) {
          Logger.warn('Server', 'maxConnections reached, rejecting new connection');
          try {
            clientSocket.close();
          } catch (e) {
            // already closed
          }
          return;
        }
        let isWebSocket: boolean = false;
        let keepAliveTimer: number | null = null;
        let readTimeoutTimer: number | null = null;
        let lastReadAt: number = Date.now();
        let socketClosed: boolean = false;
        this.clients.add(clientSocket);
        if (this.metricsEnabled) {
          this.metrics.counter('tcp_connections_total');
          this.metrics.gauge('active_connections', this.clients.size);
        }
        Logger.info('Server', 'on connect success');

        const cleanupSocket = (): void => {
          if (socketClosed) {
            return;
          }
          socketClosed = true;
          if (keepAliveTimer !== null) {
            clearTimeout(keepAliveTimer);
            keepAliveTimer = null;
          }
          if (readTimeoutTimer !== null) {
            clearTimeout(readTimeoutTimer);
            readTimeoutTimer = null;
          }
          this.clients.delete(clientSocket);
          if (this.metricsEnabled) {
            this.metrics.gauge('active_connections', this.clients.size);
          }
          try {
            clientSocket.close();
          } catch (e) {
            // already closed
          }
        };

        const resetReadTimeout = (): void => {
          if (readTimeoutTimer !== null) {
            clearTimeout(readTimeoutTimer);
          }
          lastReadAt = Date.now();
          readTimeoutTimer = setTimeout(() => {
            if (Date.now() - lastReadAt >= this.options.readTimeout) {
              Logger.info('Server', 'read timeout, closing socket');
              cleanupSocket();
            }
          }, this.options.readTimeout);
        };

        resetReadTimeout();

        let pendingBuffer: ArrayBuffer = new ArrayBuffer(0);

        const appendToPendingBuffer = (buffer: ArrayBuffer): void => {
          const current: Uint8Array = new Uint8Array(pendingBuffer);
          const incoming: Uint8Array = new Uint8Array(buffer);
          const combined: ArrayBuffer = new ArrayBuffer(current.length + incoming.length);
          const combinedView: Uint8Array = new Uint8Array(combined);
          combinedView.set(current, 0);
          combinedView.set(incoming, current.length);
          pendingBuffer = combined;
        };

        const resetKeepAliveTimer = (): void => {
          if (keepAliveTimer !== null) {
            clearTimeout(keepAliveTimer);
          }
          keepAliveTimer = setTimeout(() => {
            cleanupSocket();
          }, this.options.keepAliveTimeout);
        };

        const sendErrorResponse = async (statusCode: number, message: string, keepAlive: boolean): Promise<void> => {
          const errRes: HttpResponse = {
            statusCode: statusCode,
            headers: {},
            body: { message: message } as ESObject,
          };
          const hasError: boolean = statusCode >= 400;
          const shouldKeepAlive: boolean = keepAlive && this.options.keepAlive && !hasError;
          errRes.headers['Connection'] = shouldKeepAlive ? 'keep-alive' : 'close';
          const responseBuffer: ArrayBuffer = buildResponse(errRes);
          const sendOptions: SendOptions = { data: responseBuffer } as SendOptions;
          await this.sendWithTimeout(clientSocket, sendOptions);
          if (shouldKeepAlive) {
            resetKeepAliveTimer();
          } else {
            if (keepAliveTimer !== null) {
              clearTimeout(keepAliveTimer);
              keepAliveTimer = null;
            }
            cleanupSocket();
          }
        };

        const processSingleRequest = async (req: HttpRequest): Promise<void> => {
          const requestStart: number = Date.now();
          const requestId: string = req.requestId || '';
          const ctx: LoggerContext | undefined = requestId.length > 0 ? { requestId: requestId } : undefined;

          let upgraded: boolean = false;
          for (let i = 0; i < this.upgradeHandlers.length; i++) {
            const handler: UpgradeHandler = this.upgradeHandlers[i];
            const handled: boolean = await handler(req, clientSocket);
            if (handled) {
              upgraded = true;
              break;
            }
          }
          if (upgraded) {
            isWebSocket = true;
            try {
              clientSocket.off('message', httpMessageHandler);
            } catch (e) {
              // off may not be supported by all socket implementations; fallback to isWebSocket flag
            }
            return;
          }

          const res: HttpResponse = { statusCode: 200, headers: {}, body: {} };
          if (requestId.length > 0) {
            res.headers['X-Request-Id'] = requestId;
          }

          if (ctx) {
            Logger.info(ctx, 'Request started: ' + req.method + ' ' + req.path);
          }
          const match = this.router.match(req);
          const routeMiddlewares: MiddlewareFunction[] = match ? match.route.middlewares : [];

          try {
            await this.runMiddlewares(req, res, routeMiddlewares, async () => {
              Logger.info('Server','req.path: ' + req.path);
              Logger.info('Server','match: ' + match);
              if (!match && this.staticAssets) {
                const served: boolean = await this.staticAssets.serve(req, res);
                if (served) {
                  return;
                }
              }

              if (!match) {
                const allowedMethods: string[] = this.router.getAllowedMethods(req.path);
                if (allowedMethods.length > 0) {
                  res.headers['Allow'] = allowedMethods.join(', ');
                  throw new HttpException(405, 'Method Not Allowed');
                }
                throw new HttpException(404, 'Not Found');
              }

              req.params = match.params;
              const route = match.route;
              const controller: ESObject = this.container.resolve(route.target);
              const context: ExecutionContext = {
                request: req,
                response: res,
                target: route.target,
                methodName: route.methodName,
              };

              await this.runGuards(route.guards, context);

              const args: ESObject[] = this.router.buildArgs(route, req, res);
              await this.runPipes(route.pipes, args, route.paramHandlers, context);

              const hasResDecorator: boolean = this.hasResDecorator(route.paramHandlers);
              let handler: () => Promise<ESObject> = async (): Promise<ESObject> => {
                const method: ESObject = (controller as ESObject)[route.methodName];
                return method(...argsToArray(args));
              };

              for (let i = route.interceptors.length - 1; i >= 0; i--) {
                const interceptor: ESObject = this.container.resolve(route.interceptors[i]) as ESObject;
                const nextHandler: () => Promise<ESObject> = handler;
                const callHandler: ESObject = { handle: nextHandler } as ESObject;
                handler = async (): Promise<ESObject> => (interceptor as Interceptor).intercept(context, callHandler as CallHandler);
              }

              const result: ESObject = await handler();

              if (!hasResDecorator) {
                res.body = result || {};
              }
            });
          } catch (err) {
            if (err instanceof HttpException) {
              res.statusCode = err.statusCode;
              const errBody: ESObject = {
                statusCode: err.statusCode,
                message: err.message,
                timestamp: new Date().toISOString(),
              } as ESObject;
              res.body = errBody;
            } else {
              Logger.error('Server error: %{public}s', JSON.stringify(err));
              res.statusCode = 500;
              const errBody2: ESObject = {
                statusCode: 500,
                message: 'Internal Server Error',
                timestamp: new Date().toISOString(),
              } as ESObject;
              res.body = errBody2;
            }
          }

          const isServerError: boolean = res.statusCode >= 500;
          const shouldKeepAlive: boolean = !!req.keepAlive && this.options.keepAlive && !isServerError;
          res.headers['Connection'] = shouldKeepAlive ? 'keep-alive' : 'close';

          const responseBuffer: ArrayBuffer = buildResponse(res);
          const elapsed: number = Date.now() - requestStart;
          if (this.metricsEnabled) {
            const routeLabel: string = match ? match.route.pathPattern : req.path;
            this.metrics.counter('http_requests_total', { method: req.method, status: String(res.statusCode), route: routeLabel });
            this.metrics.histogram('http_request_duration_ms', elapsed, { method: req.method, route: routeLabel });
            if (res.statusCode >= 400) {
              this.metrics.counter('http_errors_total', { status: String(res.statusCode) });
            }
          }
          if (ctx) {
            Logger.info(ctx, 'Request completed: ' + req.method + ' ' + req.path + ' ' + res.statusCode + ' in ' + elapsed + 'ms');
          }
          const sendOptions: SendOptions = { data: responseBuffer } as SendOptions;
          await this.sendWithTimeout(clientSocket, sendOptions);

          if (shouldKeepAlive) {
            resetKeepAliveTimer();
          } else {
            if (keepAliveTimer !== null) {
              clearTimeout(keepAliveTimer);
              keepAliveTimer = null;
            }
            cleanupSocket();
          }
        };

        const processBuffer = async (): Promise<void> => {
          if (isWebSocket) return;
          resetReadTimeout();

          let requestTimer: number | null = null;
          if (this.options.requestTimeout > 0) {
            requestTimer = setTimeout(() => {
              Logger.error('Server', 'request timeout, closing socket');
              cleanupSocket();
            }, this.options.requestTimeout);
          }

          try {
            while (true) {
              if (pendingBuffer.byteLength > this.options.maxRequestSize) {
                pendingBuffer = new ArrayBuffer(0);
                await sendErrorResponse(413, 'Payload Too Large', false);
                return;
              }

              const parseOptions: ParseOptions = {
                maxHeaderSize: this.options.maxHeaderSize,
                maxBodySize: this.options.maxBodySize,
                maxFileSize: this.options.maxFileSize,
                maxFilesCount: this.options.maxFilesCount,
              };
              const parseResult: ParseResult = tryParseRequest(pendingBuffer, parseOptions);

              if (parseResult.error) {
                pendingBuffer = new ArrayBuffer(0);
                await sendErrorResponse(parseResult.error.statusCode, parseResult.error.message, false);
                return;
              }

              if (!parseResult.request) {
                // Incomplete request, wait for more data
                return;
              }

              pendingBuffer = parseResult.remaining || new ArrayBuffer(0);
              parseResult.request.requestId = generateRequestId();
              await processSingleRequest(parseResult.request);

              if (socketClosed || isWebSocket) {
                return;
              }
            }
          } finally {
            if (requestTimer !== null) {
              clearTimeout(requestTimer);
              requestTimer = null;
            }
          }
        };

        const httpMessageHandler = async (value: MessageEvent): Promise<void> => {
          appendToPendingBuffer(value.message);

          if (this.activeRequests >= this.options.maxConcurrentRequests) {
            if (this.requestQueue.length >= this.options.maxRequestQueueSize) {
              pendingBuffer = new ArrayBuffer(0);
              if (this.metricsEnabled) {
                this.metrics.counter('http_overload_total');
              }
              const overloadRes: HttpResponse = {
                statusCode: 503,
                headers: {},
                body: { message: 'Service Unavailable' } as ESObject,
              };
              const responseBuffer: ArrayBuffer = buildResponse(overloadRes);
              const sendOptions: SendOptions = { data: responseBuffer } as SendOptions;
              await this.sendWithTimeout(clientSocket, sendOptions);
              cleanupSocket();
              return;
            }
            this.requestQueue.push(() => processBuffer());
            return;
          }
          this.activeRequests++;
          try {
            await processBuffer();
          } finally {
            this.activeRequests--;
            this.processQueue();
          }
        };

        clientSocket.on('message', httpMessageHandler);

        clientSocket.on('error', (err: ESObject) => {
          Logger.error('Client socket error: %{public}s', JSON.stringify(err));
          cleanupSocket();
        });

        clientSocket.on('close', () => {
          cleanupSocket();
        });
      });

      if (callback) {
        callback();
      }
    } catch(e) {
      Logger.error('Server error: ', JSON.stringify(e));
    }
  }

  private processQueue(): void {
    if (this.requestQueue.length === 0) {
      return;
    }
    if (this.activeRequests >= this.options.maxConcurrentRequests) {
      return;
    }
    const next: (() => Promise<void>) | undefined = this.requestQueue.shift();
    if (next) {
      next().catch((err: ESObject) => {
        Logger.error('Server', 'queued request error: %{public}s', JSON.stringify(err));
      });
    }
  }

  private async sendWithTimeout(clientSocket: socket.TCPSocketConnection, sendOptions: SendOptions): Promise<void> {
    const sendPromise: Promise<void> = clientSocket.send(sendOptions);
    if (this.options.writeTimeout <= 0) {
      await sendPromise;
      return;
    }
    let timer: number | null = null;
    const timeoutPromise: Promise<void> = new Promise((_, reject) => {
      timer = setTimeout(() => {
        reject(new Error('Write timeout'));
      }, this.options.writeTimeout);
    });
    try {
      await Promise.race([sendPromise, timeoutPromise]);
    } finally {
      if (timer !== null) {
        clearTimeout(timer);
      }
    }
  }

  private hasResDecorator(paramHandlers: ParamHandler[]): boolean {
    for (let i = 0; i < paramHandlers.length; i++) {
      if (paramHandlers[i].type === ParamType.RES) {
        return true;
      }
    }
    return false;
  }

  private async runGuards(guards: Constructor[], context: ExecutionContext): Promise<void> {
    for (let i = 0; i < guards.length; i++) {
      const guard: CanActivate = this.container.resolve(guards[i]) as CanActivate;
      const allowed: boolean = await guard.canActivate(context);
      if (!allowed) {
        throw new ForbiddenException('Guard denied access');
      }
    }
  }

  private async runPipes(
    pipes: Constructor[],
    args: ESObject[],
    paramHandlers: ParamHandler[],
    context: ExecutionContext
  ): Promise<void> {
    for (let i = 0; i < paramHandlers.length; i++) {
      const handler: ParamHandler = paramHandlers[i];
      const metadata: ArgumentMetadata = {
        type: handler.type as string,
        data: handler.key,
        target: context.target,
        methodName: context.methodName,
      };

      for (let j = 0; j < pipes.length; j++) {
        const pipe: PipeTransform = this.container.resolve(pipes[j]) as PipeTransform;
        args[handler.index] = await pipe.transform(args[handler.index], metadata);
      }
    }
  }

  private runMiddlewares(
    req: HttpRequest,
    res: HttpResponse,
    routeMiddlewares: MiddlewareFunction[],
    finalHandler: () => Promise<void>
  ): Promise<void> {
    const allMiddlewares: MiddlewareFunction[] = [...this.middlewares, ...routeMiddlewares];
    let index: number = 0;

    const next: () => Promise<void> = async (): Promise<void> => {
      if (index < allMiddlewares.length) {
        const mw: MiddlewareFunction = allMiddlewares[index];
        index = index + 1;
        await mw(req, res, next);
      } else {
        await finalHandler();
      }
    };

    return next();
  }

  close(): void {
    this.closed = true;
    this.server?.off('connect');
    for (let i = 0; i < this.shutdownHooks.length; i++) {
      try {
        this.shutdownHooks[i]();
      } catch (e) {
        Logger.error('Server', 'shutdown hook error: %{public}s', JSON.stringify(e));
      }
    }
    this.clients.forEach((clientSocket: socket.TCPSocketConnection) => {
      try {
        clientSocket.close();
      } catch (e) {
        // already closed
      }
    });
    this.clients.clear();
  }
}

interface CallHandlerLike {
  handle(): Promise<ESObject>;
}

function argsToArray(args: ESObject[]): ESObject[] {
  const result: ESObject[] = [];
  for (let i = 0; i < args.length; i++) {
    result.push(args[i]);
  }
  return result;
}

function generateRequestId(): string {
  const timestamp: number = Date.now();
  const random: string = Math.floor(Math.random() * 0x100000000).toString(16).padStart(8, '0');
  return 'req_' + timestamp + '_' + random;
}
