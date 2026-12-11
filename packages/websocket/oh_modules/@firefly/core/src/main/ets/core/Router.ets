import {
  RouteDefinition,
  HttpRequest,
  HttpResponse,
  Constructor,
  ParamHandler,
  ParamType,
  UploadedFile,
  ControllerMetadata,
  MiddlewareFunction,
} from './Types';
import {
  getControllerMetadata,
  getRoutes,
  getParams,
  getGuards,
  getInterceptors,
  getPipes,
  getMiddlewares,
} from './Decorators';
import { HttpMethod } from '../common/HttpEnums';
import { Logger } from '../common/Logger';
import { BadRequestException } from '../common/HttpException';

interface ParsedRoute {
  regex: RegExp;
  keys: string[];
  route: RouteDefinition;
}

interface RouteMatch {
  route: RouteDefinition;
  params: Record<string, string>;
}

interface RouteDefItem {
  path: string;
  method: HttpMethod;
  methodName: string;
  target: Constructor;
}

export class Router {
  private routes: RouteDefinition[];
  private parsedRoutes: ParsedRoute[];

  constructor() {
    this.routes = [];
    this.parsedRoutes = [];
  }

  registerController(controllerClass: Constructor): void {
    const ctrlMeta: ControllerMetadata | undefined = getControllerMetadata(controllerClass);
    if (!ctrlMeta) {
      return;
    }

    const prefix: string = ctrlMeta.path;
    const routeDefs: RouteDefItem[] = getRoutes(controllerClass) as RouteDefItem[];

    for (let i = 0; i < routeDefs.length; i++) {
      const routeDef: RouteDefItem = routeDefs[i];
      const fullPath: string = this.normalizePath(prefix + '/' + (routeDef.path || ''));
      Logger.info(`method: ${routeDef.method}, path: ${fullPath}`);
      const paramHandlers: ParamHandler[] = getParams(controllerClass, routeDef.methodName) as ParamHandler[];
      const guards: Constructor[] = getGuards(controllerClass, routeDef.methodName);
      const interceptors: Constructor[] = getInterceptors(controllerClass, routeDef.methodName);
      const pipes: Constructor[] = getPipes(controllerClass, routeDef.methodName);
      const middlewares: MiddlewareFunction[] = getMiddlewares(controllerClass, routeDef.methodName);

      const definition: RouteDefinition = {
        fullPath: fullPath,
        pathPattern: fullPath,
        method: routeDef.method,
        target: controllerClass,
        methodName: routeDef.methodName,
        paramHandlers: paramHandlers,
        guards: guards,
        interceptors: interceptors,
        pipes: pipes,
        middlewares: middlewares,
        path: routeDef.path,
      };

      this.routes.push(definition);
      this.parsedRoutes.push(this.parsePath(fullPath, definition));
    }
  }

  private normalizePath(path: string): string {
    return '/' + path.replace(/\/+/g, '/').replace(/^\/|\/$/g, '');
  }

  private parsePath(path: string, route: RouteDefinition): ParsedRoute {
    const keys: string[] = [];
    const segments: string[] = path.split('/');
    const patternParts: string[] = [];
    for (let i = 0; i < segments.length; i++) {
      const segment: string = segments[i];
      if (segment.length === 0) {
        continue;
      }
      if (segment.startsWith(':')) {
        keys.push(segment.substring(1));
        patternParts.push('([^/]+)');
      } else {
        patternParts.push(this.escapeRegExp(segment));
      }
    }
    const pattern: string = patternParts.join('\\/');
    const regex: RegExp = new RegExp('^\\/' + pattern + '$');
    const result: ParsedRoute = { regex: regex, keys: keys, route: route } as ParsedRoute;
    return result;
  }

  private escapeRegExp(str: string): string {
    return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  }

  match(req: HttpRequest): RouteMatch | undefined {
    for (let i = 0; i < this.parsedRoutes.length; i++) {
      const parsed: ParsedRoute = this.parsedRoutes[i];
      if (parsed.route.method !== HttpMethod.ALL && parsed.route.method !== req.method) {
        continue;
      }
      const match: RegExpExecArray | null = parsed.regex.exec(req.path);
      if (match) {
        const params: Record<string, string> = {};
        for (let j = 0; j < parsed.keys.length; j++) {
          try {
            params[parsed.keys[j]] = decodeURIComponent(match[j + 1]);
          } catch (e) {
            throw new BadRequestException('Invalid URL encoding for parameter: ' + parsed.keys[j]);
          }
        }
        const result: RouteMatch = { route: parsed.route, params: params } as RouteMatch;
        return result;
      }
    }
    return undefined;
  }

  getAllowedMethods(path: string): string[] {
    const methods: string[] = [];
    for (let i = 0; i < this.parsedRoutes.length; i++) {
      const parsed: ParsedRoute = this.parsedRoutes[i];
      if (parsed.regex.exec(path)) {
        methods.push(parsed.route.method as string);
      }
    }
    return methods;
  }

  buildArgs(route: RouteDefinition, req: HttpRequest, res: HttpResponse): ESObject[] {
    const args: ESObject[] = [];
    const handlers: ParamHandler[] = route.paramHandlers || [];

    for (let i = 0; i < handlers.length; i++) {
      const handler: ParamHandler = handlers[i];
      switch (handler.type) {
        case ParamType.PARAM:
          args[handler.index] = handler.key ? req.params[handler.key] : req.params;
          break;
        case ParamType.QUERY:
          args[handler.index] = handler.key ? req.query[handler.key] : req.query;
          break;
        case ParamType.BODY:
          args[handler.index] = handler.key ? (req.body as ESObject)[handler.key] : req.body;
          break;
        case ParamType.HEADER:
          args[handler.index] = handler.key ? req.headers[handler.key.toLowerCase()] : req.headers;
          break;
        case ParamType.REQ:
          args[handler.index] = req;
          break;
        case ParamType.RES:
          args[handler.index] = res;
          break;
        case ParamType.FILE:
          if (handler.key) {
            args[handler.index] = this.findFile(req.files, handler.key);
          } else {
            args[handler.index] = req.files ? req.files[0] : undefined;
          }
          break;
        case ParamType.FILES:
          if (handler.key) {
            args[handler.index] = this.filterFiles(req.files, handler.key);
          } else {
            args[handler.index] = req.files || [];
          }
          break;
        case ParamType.CURRENT_USER:
          args[handler.index] = req.user;
          break;
      }
    }

    return args;
  }

  private findFile(files: UploadedFile[] | undefined, fieldname: string): UploadedFile | undefined {
    if (!files) {
      return undefined;
    }
    for (let i = 0; i < files.length; i++) {
      if (files[i].fieldname === fieldname) {
        return files[i];
      }
    }
    return undefined;
  }

  private filterFiles(files: UploadedFile[] | undefined, fieldname: string): UploadedFile[] {
    if (!files) {
      return [];
    }
    const result: UploadedFile[] = [];
    for (let i = 0; i < files.length; i++) {
      if (files[i].fieldname === fieldname) {
        result.push(files[i]);
      }
    }
    return result;
  }
}
