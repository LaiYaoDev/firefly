import { defineMetadata, getMetadata } from './MetadataStorage';
import { HttpMethod } from '../common/HttpEnums';
import {
  ModuleMetadata,
  ControllerMetadata,
  ParamType,
  Constructor,
  MiddlewareFunction,
} from './Types';

const MODULE_KEY = 'module:metadata';
const CONTROLLER_KEY = 'controller:metadata';
const INJECTABLE_KEY = 'injectable:metadata';
const ROUTES_KEY = 'routes:metadata';
const PARAMS_KEY = 'params:metadata';
const GUARDS_KEY = 'guards:metadata';
const INTERCEPTORS_KEY = 'interceptors:metadata';
const PIPES_KEY = 'pipes:metadata';
const MIDDLEWARES_KEY = 'middlewares:metadata';
const PUBLIC_KEY = 'jwt:public';

export type ClassDecoratorFn = (target: Object) => void;
export type MethodDecoratorFn = (target: Object, propertyKey: string) => void;
export type PropertyDecoratorFn = (target: Object, propertyKey: string) => void;
export type ParameterDecoratorFn = (target: Object, propertyKey: string, parameterIndex: number) => void;
export type InjectDecoratorFn = (target: Object, propertyKey: string, parameterIndex?: number) => void;
export type MixedDecoratorFn = (target: Object, propertyKey?: string) => void;

export function Module(metadata: ModuleMetadata): ClassDecoratorFn {
  return (target: Object) => {
    defineMetadata(MODULE_KEY, metadata, target);
  };
}

export function Controller(path: string = ''): ClassDecoratorFn {
  return (target: Object) => {
    defineMetadata(CONTROLLER_KEY, { path: path } as ControllerMetadata, target);
  };
}

export function Injectable(): ClassDecoratorFn {
  return (target: Object) => {
    defineMetadata(INJECTABLE_KEY, true, target);
  };
}

export function Inject(token: string | Constructor): InjectDecoratorFn {
  return (target: Object, propertyKey: string, parameterIndex?: number) => {
    if (parameterIndex !== undefined) {
      const existing: ESObject[] = getMetadata('inject:params', target, '__ctor__') as ESObject[] || [];
      const merged: ESObject[] = [...existing];
      merged[parameterIndex] = token;
      defineMetadata('inject:params', merged, target, '__ctor__');
    } else {
      defineMetadata('inject:property', token, target.constructor, propertyKey as string);
    }
  };
}

export function UseGuards(...guards: Constructor[]): MixedDecoratorFn {
  return (target: Object, propertyKey?: string) => {
    const key: Object = propertyKey === undefined ? target : target.constructor;
    const propKey: string = propertyKey === undefined ? '__class__' : propertyKey;
    const existing: ESObject[] = getMetadata(GUARDS_KEY, key, propKey) as ESObject[] || [];
    const merged: ESObject[] = [...existing, ...guards];
    defineMetadata(GUARDS_KEY, merged, key, propKey);
  };
}

export function UseInterceptors(...interceptors: Constructor[]): MixedDecoratorFn {
  return (target: Object, propertyKey?: string) => {
    const key: Object = propertyKey === undefined ? target : target.constructor;
    const propKey: string = propertyKey === undefined ? '__class__' : propertyKey;
    const existing: ESObject[] = getMetadata(INTERCEPTORS_KEY, key, propKey) as ESObject[] || [];
    const merged: ESObject[] = [...existing, ...interceptors];
    defineMetadata(INTERCEPTORS_KEY, merged, key, propKey);
  };
}

export function UsePipes(...pipes: Constructor[]): MixedDecoratorFn {
  return (target: Object, propertyKey?: string) => {
    const key: Object = propertyKey === undefined ? target : target.constructor;
    const propKey: string = propertyKey === undefined ? '__class__' : propertyKey;
    const existing: ESObject[] = getMetadata(PIPES_KEY, key, propKey) as ESObject[] || [];
    const merged: ESObject[] = [...existing, ...pipes];
    defineMetadata(PIPES_KEY, merged, key, propKey);
  };
}

export function UseMiddleware(...middlewares: MiddlewareFunction[]): MixedDecoratorFn {
  return (target: Object, propertyKey?: string) => {
    const key: Object = propertyKey === undefined ? target : target.constructor;
    const propKey: string = propertyKey === undefined ? '__class__' : propertyKey;
    const existing: MiddlewareFunction[] = getMetadata(MIDDLEWARES_KEY, key, propKey) as MiddlewareFunction[] || [];
    const merged: MiddlewareFunction[] = [...existing, ...middlewares];
    defineMetadata(MIDDLEWARES_KEY, merged, key, propKey);
  };
}

interface RouteRecord {
  path: string;
  method: HttpMethod;
  methodName: string;
  target: Constructor;
}

function createMethodDecorator(method: HttpMethod, path: string = ''): MethodDecoratorFn {
  return (target: Object, propertyKey: string) => {
    const existingRoutes: ESObject[] = getMetadata(ROUTES_KEY, target.constructor) as ESObject[] || [];
    const record: RouteRecord = {
      path: path,
      method: method,
      methodName: propertyKey,
      target: target.constructor as Constructor,
    };
    const mergedRoutes: ESObject[] = [...existingRoutes, record];
    defineMetadata(ROUTES_KEY, mergedRoutes, target.constructor);
  };
}

export function Get(path?: string): MethodDecoratorFn {
  return createMethodDecorator(HttpMethod.GET, path);
}

export function Post(path?: string): MethodDecoratorFn {
  return createMethodDecorator(HttpMethod.POST, path);
}

export function Put(path?: string): MethodDecoratorFn {
  return createMethodDecorator(HttpMethod.PUT, path);
}

export function Delete(path?: string): MethodDecoratorFn {
  return createMethodDecorator(HttpMethod.DELETE, path);
}

export function Patch(path?: string): MethodDecoratorFn {
  return createMethodDecorator(HttpMethod.PATCH, path);
}

export function All(path?: string): MethodDecoratorFn {
  return createMethodDecorator(HttpMethod.ALL, path);
}

interface ParamRecord {
  index: number;
  type: ParamType;
  key?: string;
}

function createParamDecorator(type: ParamType, key?: string): ParameterDecoratorFn {
  return (target: Object, propertyKey: string, parameterIndex: number) => {
    const existingParams: ESObject[] = getMetadata(PARAMS_KEY, target.constructor, propertyKey) as ESObject[] || [];
    const record: ParamRecord = { index: parameterIndex, type: type, key: key };
    const mergedParams: ESObject[] = [...existingParams, record];
    defineMetadata(PARAMS_KEY, mergedParams, target.constructor, propertyKey);
  };
}

export function PathParam(key?: string): ParameterDecoratorFn {
  return createParamDecorator(ParamType.PARAM, key);
}

export function Query(key?: string): ParameterDecoratorFn {
  return createParamDecorator(ParamType.QUERY, key);
}

export function Body(key?: string): ParameterDecoratorFn {
  return createParamDecorator(ParamType.BODY, key);
}

export function Header(key?: string): ParameterDecoratorFn {
  return createParamDecorator(ParamType.HEADER, key);
}

export function Req(): ParameterDecoratorFn {
  return createParamDecorator(ParamType.REQ);
}

export function Res(): ParameterDecoratorFn {
  return createParamDecorator(ParamType.RES);
}

export function UploadedFile(fieldname?: string): ParameterDecoratorFn {
  return createParamDecorator(ParamType.FILE, fieldname);
}

export function UploadedFiles(fieldname?: string): ParameterDecoratorFn {
  return createParamDecorator(ParamType.FILES, fieldname);
}

export function Public(): MixedDecoratorFn {
  return (target: Object, propertyKey?: string) => {
    const key: Object = propertyKey === undefined ? target : target.constructor;
    const propKey: string = propertyKey === undefined ? '__class__' : propertyKey;
    defineMetadata(PUBLIC_KEY, true, key, propKey);
  };
}

export function CurrentUser(): ParameterDecoratorFn {
  return (target: Object, propertyKey: string, parameterIndex: number) => {
    const existing: ESObject[] = getMetadata(PARAMS_KEY, target.constructor, propertyKey) as ESObject[] || [];
    const record: ParamRecord = { index: parameterIndex, type: ParamType.CURRENT_USER };
    const merged: ESObject[] = [...existing, record];
    defineMetadata(PARAMS_KEY, merged, target.constructor, propertyKey);
  };
}

export function isPublic(target: Constructor, methodName?: string): boolean {
  const classPublic: boolean = !!getMetadata(PUBLIC_KEY, target, '__class__');
  const methodPublic: boolean = methodName ? !!getMetadata(PUBLIC_KEY, target, methodName) : false;
  return classPublic || methodPublic;
}

export function getModuleMetadata(target: Object): ModuleMetadata | undefined {
  return getMetadata(MODULE_KEY, target) as ModuleMetadata;
}

export function getControllerMetadata(target: Object): ControllerMetadata | undefined {
  return getMetadata(CONTROLLER_KEY, target) as ControllerMetadata;
}

export function isInjectable(target: Object): boolean {
  return !!getMetadata(INJECTABLE_KEY, target);
}

export function getRoutes(target: Object): ESObject[] {
  return getMetadata(ROUTES_KEY, target) as ESObject[] || [];
}

export function getParams(target: Object, methodName: string): ESObject[] {
  return getMetadata(PARAMS_KEY, target, methodName) as ESObject[] || [];
}

export function getGuards(target: Object, methodName?: string): Constructor[] {
  const classGuards: ESObject[] = getMetadata(GUARDS_KEY, target, '__class__') as ESObject[] || [];
  const methodGuards: ESObject[] = methodName ? (getMetadata(GUARDS_KEY, target, methodName) as ESObject[] || []) : [];
  return [...classGuards, ...methodGuards] as Constructor[];
}

export function getInterceptors(target: Object, methodName?: string): Constructor[] {
  const classInterceptors: ESObject[] = getMetadata(INTERCEPTORS_KEY, target, '__class__') as ESObject[] || [];
  const methodInterceptors: ESObject[] = methodName ? (getMetadata(INTERCEPTORS_KEY, target, methodName) as ESObject[] || []) : [];
  return [...classInterceptors, ...methodInterceptors] as Constructor[];
}

export function getPipes(target: Object, methodName?: string): Constructor[] {
  const classPipes: ESObject[] = getMetadata(PIPES_KEY, target, '__class__') as ESObject[] || [];
  const methodPipes: ESObject[] = methodName ? (getMetadata(PIPES_KEY, target, methodName) as ESObject[] || []) : [];
  return [...classPipes, ...methodPipes] as Constructor[];
}

export function getMiddlewares(target: Object, methodName?: string): MiddlewareFunction[] {
  const classMiddlewares: MiddlewareFunction[] = getMetadata(MIDDLEWARES_KEY, target, '__class__') as MiddlewareFunction[] || [];
  const methodMiddlewares: MiddlewareFunction[] = methodName ? (getMetadata(MIDDLEWARES_KEY, target, methodName) as MiddlewareFunction[] || []) : [];
  return [...classMiddlewares, ...methodMiddlewares];
}
