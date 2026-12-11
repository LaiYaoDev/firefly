import { Module, Constructor } from '@firefly/core';
import { JwtService } from './JwtService';
import { JwtGuard } from './JwtGuard';

export interface JwtSignModuleOptions {
  expiresIn?: number;
  issuer?: string;
  audience?: string;
}

export interface JwtModuleOptions {
  secret: string;
  signOptions?: JwtSignModuleOptions;
}

export function createJwtModule(options: JwtModuleOptions): Constructor {
  if (!options || !options.secret || options.secret.length === 0) {
    throw new Error('JwtModule requires a non-empty secret');
  }

  @Module({
    providers: [
      JwtGuard,
      {
        provide: JwtService,
        useValue: new JwtService(options.secret),
      },
    ],
    exports: [JwtService, JwtGuard],
  })
  class DynamicJwtModule {}

  return DynamicJwtModule;
}
