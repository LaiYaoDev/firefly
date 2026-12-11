import { Constructor, MiddlewareFunction } from '@firefly/core';
import { generateSwaggerDocument, buildSwaggerUIHtml } from './SwaggerGenerator';
import { SwaggerOptions } from './Types';

/**
 * 创建 Swagger UI 中间件，挂载指定 path 的文档页面与 OpenAPI JSON。
 * 通过 WebServer.use() 注册，例如：
 *   server.use(createSwaggerMiddleware(AppModule, '/swagger', { title: 'API' }));
 */
export function createSwaggerMiddleware(
  module: Constructor,
  path: string = '/swagger',
  options?: SwaggerOptions
): MiddlewareFunction {
  const doc: ESObject = generateSwaggerDocument(module, options || {} as ESObject);
  const swaggerJson: string = JSON.stringify(doc);
  const swaggerHtml: string = buildSwaggerUIHtml(path + '/json');

  return async (req, res, next) => {
    if (req.path === path) {
      res.statusCode = 200;
      res.headers['Content-Type'] = 'text/html; charset=utf-8';
      res.body = swaggerHtml;
      return;
    }
    if (req.path === path + '/json') {
      res.statusCode = 200;
      res.headers['Content-Type'] = 'application/json; charset=utf-8';
      res.body = swaggerJson;
      return;
    }
    await next();
  };
}
