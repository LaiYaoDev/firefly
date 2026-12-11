import { Module } from '@firefly/core';
import { createJwtModule } from '@firefly/jwt';
import { UserController } from '../controllers/UserController';
import { AuthController } from '../controllers/AuthController';
import { ProductController } from '../controllers/ProductController';
import { UserService } from '../services/UserService';
import { ProductRepository } from '../repositories/ProductRepository';
import { ChatGateway } from '../gateways/ChatGateway';

const JwtModule = createJwtModule({
  secret: 'harmony-os-jwt-secret-key',
  signOptions: { expiresIn: 3600 },
});

@Module({
  imports: [JwtModule],
  controllers: [UserController, AuthController, ProductController],
  providers: [
    UserService,
    ProductRepository,
    ChatGateway,
  ],
})
export class AppModule {}
