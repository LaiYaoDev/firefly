import { Controller, Post, Body, Public, Injectable, Inject, BadRequestException } from '@firefly/core';
import { JwtService } from '@firefly/jwt';
import type { JwtPayload } from '@firefly/jwt';

interface LoginDto {
  username: string;
  password: string;
}

@Injectable()
@Controller('auth')
export class AuthController {
  @Inject(JwtService)
  private jwtService!: JwtService;

  private users: Map<string, string> = new Map([
    ['admin', 'admin123'],
    ['user', 'user123'],
  ]);

  @Post('login')
  @Public()
  async login(@Body() body: LoginDto): Promise<ESObject> {
    const username: string = body.username;
    const password: string = body.password;
    if (!username || !password) {
      throw new BadRequestException('Username and password are required');
    }

    const storedPassword: string | undefined = this.users.get(username);
    if (storedPassword !== password) {
      throw new BadRequestException('Invalid username or password');
    }

    const payload: JwtPayload = {
      sub: username,
      roles: username === 'admin' ? ['admin'] : ['user'],
    };
    const accessToken: string = await this.jwtService.sign(payload, { expiresIn: 3600 });

    return { accessToken: accessToken, user: payload };
  }

  @Post('refresh')
  @Public()
  async refresh(@Body('token') token?: string): Promise<ESObject> {
    if (!token) {
      throw new BadRequestException('Token is required');
    }
    const payload: JwtPayload = await this.jwtService.verify(token, { clockTolerance: 60 });
    const newPayload: JwtPayload = {
      sub: payload.sub,
      roles: payload.roles,
    };
    const newToken: string = await this.jwtService.sign(newPayload, { expiresIn: 3600 });
    return { accessToken: newToken } as ESObject;
  }
}
