// ========== @firefly/swagger — Swagger 模块 ==========
export { generateSwaggerDocument, buildSwaggerUIHtml } from './src/main/ets/swagger/SwaggerGenerator';
export { createSwaggerMiddleware } from './src/main/ets/swagger/SwaggerMiddleware';
export {
  ApiTags,
  ApiOperation,
  ApiResponse,
  ApiProperty,
  ApiParam,
  ApiQuery,
  ApiBody,
} from './src/main/ets/swagger/Decorators';
export type {
  SwaggerOptions,
  ApiOperationMetadata,
  ApiResponseMetadata,
  ApiPropertyMetadata,
} from './src/main/ets/swagger/Types';
