# @firefly/swagger

Firefly WebServer 的 Swagger 模块（HAR），基于装饰器元数据生成 OpenAPI 3.0 文档与 Swagger UI。

## 安装

```bash
ohpm i @firefly/swagger
```

## 内容

- **生成器**：`generateSwaggerDocument(module, options)` — 扫描 `@Controller` 路由与元数据生成 OpenAPI JSON；`buildSwaggerUIHtml(jsonUrl)` — 独立 HTML 页面
- **中间件**：`createSwaggerMiddleware(module, path?, options?)` — 同时挂载 UI 页面与 `{path}/json`
- **装饰器**：`@ApiTags` `@ApiOperation` `@ApiResponse` `@ApiParam` `@ApiQuery` `@ApiBody` `@ApiProperty`
- **类型**：`SwaggerOptions` / `ApiOperationMetadata` / `ApiResponseMetadata` / `ApiPropertyMetadata`

## 用法

```ts
import { createSwaggerMiddleware } from '@firefly/swagger';

server.use(createSwaggerMiddleware(AppModule, '/swagger', {
  title: 'WebServer API',
  version: '1.0.0',
}));
```

访问 `http://<ip>:<port>/swagger` 查看 UI，`/swagger/json` 获取原始 OpenAPI JSON。
