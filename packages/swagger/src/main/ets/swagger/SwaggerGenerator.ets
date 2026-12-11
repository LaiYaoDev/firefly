import { Constructor, RouteDefinition, HttpMethod, getModuleMetadata, getControllerMetadata, getRoutes, getParams, getMetadata } from '@firefly/core';
import { SwaggerOptions } from './Types';

export interface SwaggerDocument {
  openapi: string;
  info: SwaggerInfo;
  paths: Record<string, ESObject>;
  components: SwaggerComponents;
  tags: SwaggerTag[];
}

interface SwaggerInfo {
  title: string;
  version: string;
  description?: string;
}

interface SwaggerComponents {
  schemas: Record<string, ESObject>;
}

interface SwaggerTag {
  name: string;
  description?: string;
}

interface SwaggerOperation {
  tags: string[];
  summary: string;
  description: string;
  parameters?: ESObject[];
  requestBody?: ESObject;
  responses: Record<string, ESObject>;
}

interface ParameterItem {
  name: string;
  in: string;
  required?: boolean;
  schema: ESObject;
}

interface RequestBodyItem {
  required?: boolean;
  content?: ESObject;
}

interface ResponseItem {
  description: string;
  content?: ESObject;
}

export function generateSwaggerDocument(
  module: Constructor,
  options: SwaggerOptions = {}
): SwaggerDocument {
  const metadata = getModuleMetadata(module);
  const controllers: Constructor[] = metadata ? (metadata.controllers || []) : [];

  const paths: Record<string, ESObject> = {};
  const schemas: Record<string, ESObject> = {};
  const tags: SwaggerTag[] = [];
  const tagNames: Set<string> = new Set();

  for (let i = 0; i < controllers.length; i++) {
    const ctrlClass: Constructor = controllers[i];
    const ctrlMeta = getControllerMetadata(ctrlClass);
    const prefix: string = ctrlMeta ? ctrlMeta.path : '';
    const ctrlTag: string = getMetadata('swagger:tag', ctrlClass, '__class__') as string || (ctrlClass as ESObject).name || 'default';
    const tagDesc: string | undefined = getMetadata('swagger:tag_desc', ctrlClass, '__class__') as string;
    if (!tagNames.has(ctrlTag)) {
      tagNames.add(ctrlTag);
      tags.push({ name: ctrlTag, description: tagDesc });
    }

    const routeDefs: RouteDefinition[] = getRoutes(ctrlClass) as RouteDefinition[];
    for (let j = 0; j < routeDefs.length; j++) {
      const routeDef: RouteDefinition = routeDefs[j];
      const routePath: string = routeDef.path || '';
      const fullPath: string = '/' + (prefix + '/' + routePath).replace(/\/+/g, '/').replace(/^\/|\/$/g, '');
      const swaggerPath: string = fullPath.replace(/:([^/]+)/g, '{$1}');

      const method: string = routeDef.method.toLowerCase();
      if (!paths[swaggerPath]) {
        paths[swaggerPath] = {};
      }

      const operationMeta: ApiOperationMetadata | undefined = getMetadata('swagger:operation', ctrlClass, routeDef.methodName) as ApiOperationMetadata;
      const responsesMeta: ApiResponseMetadataItem[] = getMetadata('swagger:responses', ctrlClass, routeDef.methodName) as ApiResponseMetadataItem[] || [];
      const paramHandlers: ParamHandlerItem[] = getParams(ctrlClass, routeDef.methodName) as ParamHandlerItem[];

      const parameters: ESObject[] = [];
      const requestBody: RequestBodyItem = {};

      for (let k = 0; k < paramHandlers.length; k++) {
        const ph: ParamHandlerItem = paramHandlers[k];
        if (ph.type === 'param') {
          const paramItem: ParameterItem = {
            name: ph.key || 'id',
            in: 'path',
            required: true,
            schema: { type: 'string' } as ESObject,
          };
          parameters.push(paramItem);
        } else if (ph.type === 'query') {
          const paramItem: ParameterItem = {
            name: ph.key || 'query',
            in: 'query',
            schema: { type: 'string' } as ESObject,
          };
          parameters.push(paramItem);
        } else if (ph.type === 'body') {
          requestBody.required = true;
          requestBody.content = {
            'application/json': {
              schema: { type: 'object' } as ESObject,
            } as ESObject,
          } as ESObject;
        }
      }

      const responses: Record<string, ESObject> = {};
      for (let k = 0; k < responsesMeta.length; k++) {
        const r: ApiResponseMetadataItem = responsesMeta[k];
        const resp: ResponseItem = { description: r.description || '' };
        if (r.type) {
          resp.content = { 'application/json': { schema: { type: 'object' } as ESObject } as ESObject } as ESObject;
        }
        responses[String(r.status)] = resp;
      }
      if (!responses['200'] && !responses['201']) {
        responses['200'] = { description: 'Success' };
      }

      const operation: SwaggerOperation = {
        tags: [ctrlTag],
        summary: operationMeta ? operationMeta.summary || '' : '',
        description: operationMeta ? operationMeta.description || '' : '',
        responses: responses,
      };
      if (parameters.length > 0) {
        operation.parameters = parameters;
      }
      if (requestBody.required) {
        operation.requestBody = requestBody;
      }

      (paths[swaggerPath] as Record<string, ESObject>)[method] = operation;
    }
  }

  return {
    openapi: '3.0.0',
    info: {
      title: options.title || 'API Documentation',
      version: options.version || '1.0.0',
      description: options.description,
    },
    paths: paths,
    components: { schemas: schemas },
    tags: tags,
  };
}

export function buildSwaggerUIHtml(jsonUrl: string): string {
  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>Swagger UI</title>
<link rel="stylesheet" href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css">
</head>
<body>
<div id="swagger-ui"></div>
<script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
<script>
SwaggerUIBundle({
  url: '` + jsonUrl + `',
  dom_id: '#swagger-ui',
  presets: [SwaggerUIBundle.presets.apis, SwaggerUIBundle.presets.standalone],
});
</script>
</body>
</html>`;
}

interface ApiOperationMetadata {
  summary?: string;
  description?: string;
}

interface ApiResponseMetadataItem {
  status: number;
  description?: string;
  type?: Constructor;
}

interface ParamHandlerItem {
  type: string;
  key?: string;
}
