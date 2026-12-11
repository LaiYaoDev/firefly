import { HttpMethod } from '../common/HttpEnums';
import { LoggerOptions } from '../common/Logger';

export type Constructor = Function

export interface RouteDefinition {
  fullPath: string;
  pathPattern: string;
  method: HttpMethod;
  target: Constructor;
  methodName: string;
  paramHandlers: ParamHandler[];
  guards: Constructor[];
  interceptors: Constructor[];
  pipes: Constructor[];
  middlewares: MiddlewareFunction[];
  path?: string;
}

export interface HttpRequest {
  method: string;
  path: string;
  headers: Record<string, string>;
  query: Record<string, string>;
  params: Record<string, string>;
  body?: ESObject | string | MultipartBody;
  rawBody?: string;
  rawBuffer?: ArrayBuffer;
  files?: UploadedFile[];
  user?: ESObject;
  keepAlive?: boolean;
  requestId?: string;
}

export function createHttpRequest(
  method: string,
  path: string,
  headers: Record<string, string> = {},
  query: Record<string, string> = {},
  params: Record<string, string> = {},
  body?: ESObject | string | MultipartBody
): HttpRequest {
  return {
    method: method,
    path: path,
    headers: headers,
    query: query,
    params: params,
    body: body,
  } as HttpRequest;
}

export interface HttpResponse {
  statusCode: number;
  headers: Record<string, string>;
  body: string | ESObject | ArrayBuffer;
}

export type NextFunction = () => void | Promise<void>;
export type MiddlewareFunction = (req: HttpRequest, res: HttpResponse, next: NextFunction) => void | Promise<void>;

export interface ParamHandler {
  index: number;
  type: ParamType;
  key?: string;
}

export enum ParamType {
  PARAM = 'param',
  QUERY = 'query',
  BODY = 'body',
  HEADER = 'header',
  REQ = 'req',
  RES = 'res',
  CUSTOM = 'custom',
  FILE = 'file',
  FILES = 'files',
  SOCKET = 'socket',
  MESSAGE_BODY = 'message_body',
  CURRENT_USER = 'current_user',
}

export interface ModuleMetadata {
  controllers?: Constructor[];
  providers?: (Constructor | Provider)[];
  imports?: Constructor[];
  exports?: (Constructor | string)[];
}

export interface Provider {
  provide: string | Constructor;
  useClass?: Constructor;
  useValue?: ESObject;
  useFactory?: (...args: ESObject[]) => ESObject;
  inject?: (string | Constructor)[];
}

export interface ControllerMetadata {
  path: string;
}

export interface ExecutionContext {
  request: HttpRequest;
  response: HttpResponse;
  target: Constructor;
  methodName: string;
}

export interface CanActivate {
  canActivate(context: ExecutionContext): boolean | Promise<boolean>;
}

export interface CallHandler {
  handle(): Promise<ESObject>;
}

export interface Interceptor {
  intercept(context: ExecutionContext, next: CallHandler): Promise<ESObject>;
}

export interface PipeTransform<T = ESObject, R = ESObject> {
  transform(value: T, metadata?: ArgumentMetadata): R | Promise<R>;
}

export interface ArgumentMetadata {
  type: string;
  data?: string;
  target: Constructor;
  methodName: string;
}

export class UploadedFile {
  fieldname: string;
  originalname: string;
  mimetype: string;
  encoding: string;
  size: number;
  buffer: ArrayBuffer;

  constructor(
    fieldname: string,
    originalname: string,
    mimetype: string,
    encoding: string,
    size: number,
    buffer: ArrayBuffer
  ) {
    this.fieldname = fieldname;
    this.originalname = originalname;
    this.mimetype = mimetype;
    this.encoding = encoding;
    this.size = size;
    this.buffer = buffer;
  }
}

export interface MultipartBody {
  fields: Record<string, string>;
  files: UploadedFile[];
}

export interface StaticAssetsOptions {
  prefix?: string;
  index?: string | boolean;
  maxAge?: number;
}

export interface WebServerOptions {
  port?: number;
  host?: string;
  maxHeaderSize?: number;
  maxBodySize?: number;
  maxRequestSize?: number;
  keepAlive?: boolean;
  keepAliveTimeout?: number;
  readTimeout?: number;
  writeTimeout?: number;
  requestTimeout?: number;
  shutdownTimeout?: number;
  maxConnections?: number;
  maxConcurrentRequests?: number;
  maxRequestQueueSize?: number;
  maxFileSize?: number;
  maxFilesCount?: number;
  staticAssetsRootPath?: string;
  staticAssetsOptions?: StaticAssetsOptions;
  logger?: LoggerOptions;
  cors?: boolean | CorsOptions;
  metricsEnabled?: boolean;
  metricsPath?: string;
}

export interface CorsOptions {
  origin?: string | string[] | boolean | ((origin: string) => boolean);
  methods?: string[];
  allowedHeaders?: string[];
  exposedHeaders?: string[];
  credentials?: boolean;
  maxAge?: number;
}

export interface ColumnMetadata {
  propertyKey: string;
  name: string;
  type: string;
  nullable?: boolean;
  defaultValue?: ESObject;
}

export interface EntityMetadata {
  tableName: string;
  columns: ColumnMetadata[];
  primaryKey: string;
  autoIncrement?: boolean;
}

