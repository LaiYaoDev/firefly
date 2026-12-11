import { Injectable, Inject, isPublic, CanActivate, ExecutionContext, HttpRequest, UnauthorizedException } from '@firefly/core';
import { JwtService } from './JwtService';
import { JwtPayload } from './Types';

@Injectable()
export class JwtGuard implements CanActivate {
  @Inject(JwtService)
  private jwtService!: JwtService;

  async canActivate(context: ExecutionContext): Promise<boolean> {
    if (isPublic(context.target, context.methodName)) {
      return true;
    }

    if (!this.jwtService) {
      throw new UnauthorizedException('JwtService not available');
    }

    const authHeader: string = context.request.headers['authorization'];
    if (!authHeader || authHeader.indexOf('Bearer ') !== 0) {
      throw new UnauthorizedException('Missing or invalid Authorization header');
    }

    const token: string = authHeader.substring(7);
    try {
      const payload: JwtPayload = await this.jwtService.verify(token);
      (context.request as HttpRequest).user = payload;
      return true;
    } catch (e) {
      throw new UnauthorizedException('Invalid token: ' + (e as Error).message);
    }
  }
}
