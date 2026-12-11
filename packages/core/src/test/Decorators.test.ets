import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import {
  Controller,
  Get,
  UseGuards,
  UseInterceptors,
  UsePipes,
  UseMiddleware,
  getGuards,
  getInterceptors,
  getPipes,
  getMiddlewares,
} from '../main/ets/core/Decorators';
import { HttpRequest, HttpResponse } from '../main/ets/core/Types';

class GuardA {}
class GuardB {}
class InterceptorA {}
class PipeA {}
class PipeB {}

export default function decoratorsTest() {
  describe('Decorators metadata isolation', () => {
    it('getGuards should not mutate class-level metadata across methods', 0, () => {
      @Controller('users')
      @UseGuards(GuardA)
      class TestController {
        @Get('list')
        @UseGuards(GuardB)
        list() {}

        @Get('profile')
        profile() {}
      }

      const method1Guards = getGuards(TestController, 'list');
      expect(method1Guards.length).assertEqual(2);
      expect(method1Guards[0]).assertEqual(GuardA);
      expect(method1Guards[1]).assertEqual(GuardB);

      const classGuards = getGuards(TestController, '__class__');
      expect(classGuards.length).assertEqual(1);
      expect(classGuards[0]).assertEqual(GuardA);

      const method2Guards = getGuards(TestController, 'profile');
      expect(method2Guards.length).assertEqual(1);
      expect(method2Guards[0]).assertEqual(GuardA);
    });

    it('getInterceptors should return copies', 0, () => {
      @Controller('items')
      @UseInterceptors(InterceptorA)
      class ItemController {
        @Get('one')
        one() {}
      }

      const first = getInterceptors(ItemController, 'one');
      const second = getInterceptors(ItemController, 'one');
      expect(first.length).assertEqual(1);
      expect(first[0]).assertEqual(InterceptorA);
      expect(first === second).assertFalse();
    });

    it('getPipes should return copies', 0, () => {
      @Controller('orders')
      @UsePipes(PipeA)
      class OrderController {
        @Get('find')
        @UsePipes(PipeB)
        find() {}
      }

      const first = getPipes(OrderController, 'find');
      const second = getPipes(OrderController, 'find');
      expect(first.length).assertEqual(2);
      expect(first[0]).assertEqual(PipeA);
      expect(first[1]).assertEqual(PipeB);
      expect(first === second).assertFalse();
    });

    it('getMiddlewares should merge class-level and method-level middlewares', 0, () => {
      const classMw = (req: HttpRequest, res: HttpResponse, next: () => void) => next();
      const methodMw = (req: HttpRequest, res: HttpResponse, next: () => void) => next();

      @Controller('products')
      @UseMiddleware(classMw)
      class ProductController {
        @Get('list')
        @UseMiddleware(methodMw)
        list() {}

        @Get('detail')
        detail() {}
      }

      const methodMws = getMiddlewares(ProductController, 'list');
      expect(methodMws.length).assertEqual(2);
      expect(methodMws[0]).assertEqual(classMw);
      expect(methodMws[1]).assertEqual(methodMw);

      const classMws = getMiddlewares(ProductController, '__class__');
      expect(classMws.length).assertEqual(1);
      expect(classMws[0]).assertEqual(classMw);

      const detailMws = getMiddlewares(ProductController, 'detail');
      expect(detailMws.length).assertEqual(1);
      expect(detailMws[0]).assertEqual(classMw);
    });
  });
}
