import { Constructor } from '@firefly/core';

export interface SwaggerOptions {
  title?: string;
  version?: string;
  description?: string;
}

export interface ApiOperationMetadata {
  summary?: string;
  description?: string;
}

export interface ApiResponseMetadata {
  status: number;
  description?: string;
  type?: Constructor;
}

export interface ApiPropertyMetadata {
  type?: string;
  description?: string;
  required?: boolean;
  example?: ESObject;
  isArray?: boolean;
  enum?: ESObject[];
}
