// ========== @firefly/core — WebServer 框架核心 ==========
export { WebServer } from './src/main/ets/core/Server';
export type { UpgradeHandler, ShutdownHook } from './src/main/ets/core/Server';
export { Container } from './src/main/ets/core/Container';
export { Router } from './src/main/ets/core/Router';
export { StaticAssets } from './src/main/ets/core/StaticAssets';
export { parseMultipart } from './src/main/ets/core/FileUploader';
export { defineMetadata, getMetadata, hasMetadata, getPropertyKeys } from './src/main/ets/core/MetadataStorage';
export {
  Module,
  Controller,
  Injectable,
  Inject,
  Get,
  Post,
  Put,
  Delete,
  Patch,
  All,
  PathParam,
  Query,
  Body,
  Header,
  Req,
  Res,
  UseGuards,
  UseInterceptors,
  UsePipes,
  UseMiddleware,
  UploadedFile,
  UploadedFiles,
  Public,
  CurrentUser,
  isPublic,
  getModuleMetadata,
  getControllerMetadata,
  isInjectable,
  getRoutes,
  getParams,
  getGuards,
  getInterceptors,
  getPipes,
  getMiddlewares,
} from './src/main/ets/core/Decorators';
export type {
  ClassDecoratorFn,
  MethodDecoratorFn,
  PropertyDecoratorFn,
  ParameterDecoratorFn,
  InjectDecoratorFn,
  MixedDecoratorFn,
} from './src/main/ets/core/Decorators';
export { ParamType, UploadedFile as UploadedFileModel, createHttpRequest } from './src/main/ets/core/Types';
export { HttpMethod, HttpStatusCode } from './src/main/ets/common/HttpEnums';
export {
  HttpException,
  BadRequestException,
  NotFoundException,
  UnauthorizedException,
  ForbiddenException,
  InternalServerErrorException,
  PayloadTooLargeException,
  RequestHeaderFieldsTooLargeException,
} from './src/main/ets/common/HttpException';
export { Logger } from './src/main/ets/common/Logger';
export type { LoggerOptions, LoggerContext } from './src/main/ets/common/Logger';
export { ValidationPipe } from './src/main/ets/core/pipes/ValidationPipe';
export { LoggingInterceptor } from './src/main/ets/core/interceptors/LoggingInterceptor';
export { corsMiddleware } from './src/main/ets/core/middlewares/CorsMiddleware';
export { MetricsCollector } from './src/main/ets/core/metrics/MetricsCollector';
export type { MetricLabels } from './src/main/ets/core/metrics/MetricsCollector';

export type {
  Constructor,
  RouteDefinition,
  HttpRequest,
  HttpResponse,
  MiddlewareFunction,
  NextFunction,
  ParamHandler,
  ModuleMetadata,
  Provider,
  ControllerMetadata,
  ExecutionContext,
  CanActivate,
  CallHandler,
  Interceptor,
  PipeTransform,
  ArgumentMetadata,
  UploadedFile as IUploadedFile,
  MultipartBody,
  StaticAssetsOptions,
  WebServerOptions,
  CorsOptions,
  ColumnMetadata,
  EntityMetadata,
} from './src/main/ets/core/Types';
