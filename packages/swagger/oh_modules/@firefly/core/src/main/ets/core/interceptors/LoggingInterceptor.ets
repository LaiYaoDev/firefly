import { Injectable } from '../Decorators';
import { Interceptor, ExecutionContext, CallHandler } from '../Types';
import { Logger, LoggerContext } from '../../common/Logger';

@Injectable()
export class LoggingInterceptor implements Interceptor {
  async intercept(context: ExecutionContext, next: CallHandler): Promise<Object> {
    const start: number = Date.now();
    const requestId: string = context.request.requestId || '';
    const ctx: LoggerContext | undefined = requestId.length > 0 ? { requestId: requestId } : undefined;

    if (ctx) {
      Logger.info(ctx, '[Interceptor] ' + context.request.method + ' ' + context.request.path + ' - start');
    } else {
      Logger.info('[Interceptor] ' + context.request.method + ' ' + context.request.path + ' - start');
    }

    const result: Object = await next.handle();

    const elapsed: number = Date.now() - start;
    if (ctx) {
      Logger.info(ctx, '[Interceptor] ' + context.request.method + ' ' + context.request.path + ' - done in ' + elapsed + 'ms');
    } else {
      Logger.info('[Interceptor] ' + context.request.method + ' ' + context.request.path + ' - done in ' + elapsed + 'ms');
    }
    return result;
  }
}
