import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import { Controller, Get, Post, PathParam, UseGuards } from '../main/ets/core/Decorators';
import { Router } from '../main/ets/core/Router';
import { HttpMethod } from '../main/ets/common/HttpEnums';
import { createHttpRequest } from '../main/ets/core/Types';

class TestGuard {}

export default function routerTest() {
  describe('Router', () => {
    it('should escape regex special characters in static path', 0, () => {
      @Controller('api/v1.0')
      class TestController {
        @Get('test')
        test() {}
      }

      const router = new Router();
      router.registerController(TestController);

      const req = createHttpRequest('GET', '/api/v1.0/test');

      const match = router.match(req);
      expect(match !== null).assertTrue();
      expect(match?.route.methodName).assertEqual('test');
    });

    it('should extract path parameters', 0, () => {
      @Controller('users')
      class UserController {
        @Get(':id')
        findOne(@PathParam('id') id: string) {}
      }

      const router = new Router();
      router.registerController(UserController);

      const req = createHttpRequest('GET', '/users/42');

      const match = router.match(req);
      expect(match !== null).assertTrue();
      expect(match?.params['id']).assertEqual('42');
    });

    it('should return allowed methods for 405 handling', 0, () => {
      @Controller('items')
      class ItemController {
        @Get()
        list() {}

        @Post()
        create() {}
      }

      const router = new Router();
      router.registerController(ItemController);

      const allowed = router.getAllowedMethods('/items');
      expect(allowed.length).assertEqual(2);
      expect(allowed.indexOf('GET') >= 0).assertTrue();
      expect(allowed.indexOf('POST') >= 0).assertTrue();
    });

    it('should not pollute class-level guards across methods', 0, () => {
      @Controller('admin')
      @UseGuards(TestGuard)
      class AdminController {
        @Get('public')
        public() {}

        @Get('private')
        private() {}
      }

      const router = new Router();
      router.registerController(AdminController);

      const req1 = createHttpRequest('GET', '/admin/public');
      const req2 = createHttpRequest('GET', '/admin/private');

      const match1 = router.match(req1);
      const match2 = router.match(req2);

      expect(match1?.route.guards.length).assertEqual(1);
      expect(match2?.route.guards.length).assertEqual(1);
      expect(match1?.route.guards[0]).assertEqual(TestGuard);
      expect(match2?.route.guards[0]).assertEqual(TestGuard);
    });
  });
}
