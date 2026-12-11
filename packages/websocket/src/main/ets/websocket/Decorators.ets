import { defineMetadata, getMetadata, ParamType } from '@firefly/core';

const WS_GATEWAY_KEY = 'ws:gateway';
const WS_ROUTES_KEY = 'ws:routes';
const PARAMS_KEY = 'params:metadata';

export interface WsGatewayMetadata {
  namespace: string;
}

interface WsRouteRecord {
  event: string;
  methodName: string;
  paramHandlers: ESObject[];
}

interface ParamRecord {
  index: number;
  type: ParamType;
  key?: string;
}

export function WebSocketGateway(namespace?: string): (target: Object) => void {
  return (target: Object) => {
    const meta: WsGatewayMetadata = { namespace: namespace || '/' };
    defineMetadata(WS_GATEWAY_KEY, meta, target);
  };
}

export function SubscribeMessage(event: string): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    const existing: ESObject[] = getMetadata(WS_ROUTES_KEY, target.constructor) as ESObject[] || [];
    const paramHandlers: ESObject[] = getMetadata(PARAMS_KEY, target.constructor, propertyKey) as ESObject[] || [];
    const record: WsRouteRecord = {
      event: event,
      methodName: propertyKey,
      paramHandlers: paramHandlers,
    };
    const merged: ESObject[] = [...existing, record];
    defineMetadata(WS_ROUTES_KEY, merged, target.constructor);
  };
}

export function ConnectedSocket(): (target: Object, propertyKey: string, parameterIndex: number) => void {
  return (target: Object, propertyKey: string, parameterIndex: number) => {
    const existing: ESObject[] = getMetadata(PARAMS_KEY, target.constructor, propertyKey) as ESObject[] || [];
    const record: ParamRecord = { index: parameterIndex, type: ParamType.SOCKET };
    const merged: ESObject[] = [...existing, record];
    defineMetadata(PARAMS_KEY, merged, target.constructor, propertyKey);
  };
}

export function MessageBody(key?: string): (target: Object, propertyKey: string, parameterIndex: number) => void {
  return (target: Object, propertyKey: string, parameterIndex: number) => {
    const existing: ESObject[] = getMetadata(PARAMS_KEY, target.constructor, propertyKey) as ESObject[] || [];
    const record: ParamRecord = { index: parameterIndex, type: ParamType.MESSAGE_BODY, key: key };
    const merged: ESObject[] = [...existing, record];
    defineMetadata(PARAMS_KEY, merged, target.constructor, propertyKey);
  };
}

export function getWebSocketGatewayMetadata(target: Object): WsGatewayMetadata | undefined {
  return getMetadata(WS_GATEWAY_KEY, target) as WsGatewayMetadata;
}

export function getWsRoutes(target: Object): ESObject[] {
  return getMetadata(WS_ROUTES_KEY, target) as ESObject[] || [];
}
