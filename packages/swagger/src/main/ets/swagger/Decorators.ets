import { defineMetadata, getMetadata, Constructor } from '@firefly/core';
import { ApiOperationMetadata, ApiResponseMetadata, ApiPropertyMetadata } from './Types';

interface ApiParamRecord {
  name: string;
  description?: string;
  required?: boolean;
}

interface ApiBodyRecord {
  description?: string;
  type?: Constructor;
}

export function ApiTags(tag: string, description?: string): (target: Object) => void {
  return (target: Object) => {
    defineMetadata('swagger:tag', tag, target, '__class__');
    if (description) {
      defineMetadata('swagger:tag_desc', description, target, '__class__');
    }
  };
}

export function ApiOperation(metadata: ApiOperationMetadata): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    defineMetadata('swagger:operation', metadata, target.constructor, propertyKey);
  };
}

export function ApiResponse(metadata: ApiResponseMetadata): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    const existing: ESObject[] = getMetadata('swagger:responses', target.constructor, propertyKey) as ESObject[] || [];
    const merged: ESObject[] = [...existing, metadata];
    defineMetadata('swagger:responses', merged, target.constructor, propertyKey);
  };
}

export function ApiProperty(metadata?: ApiPropertyMetadata): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    const existing: ESObject = getMetadata('swagger:properties', target.constructor);
    const map: ESObject = existing || {};
    (map as ESObject)[propertyKey] = metadata || {};
    defineMetadata('swagger:properties', map, target.constructor);
  };
}

export function ApiParam(name: string, description?: string, required?: boolean): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    const existing: ESObject[] = getMetadata('swagger:api_params', target.constructor, propertyKey) as ESObject[] || [];
    const record: ApiParamRecord = { name: name, description: description, required: required };
    const merged: ESObject[] = [...existing, record];
    defineMetadata('swagger:api_params', merged, target.constructor, propertyKey);
  };
}

export function ApiQuery(name: string, description?: string, required?: boolean): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    const existing: ESObject[] = getMetadata('swagger:api_queries', target.constructor, propertyKey) as ESObject[] || [];
    const record: ApiParamRecord = { name: name, description: description, required: required };
    const merged: ESObject[] = [...existing, record];
    defineMetadata('swagger:api_queries', merged, target.constructor, propertyKey);
  };
}

export function ApiBody(description?: string, type?: Constructor): (target: Object, propertyKey: string) => void {
  return (target: Object, propertyKey: string) => {
    const record: ApiBodyRecord = { description: description, type: type };
    defineMetadata('swagger:api_body', record, target.constructor, propertyKey);
  };
}
