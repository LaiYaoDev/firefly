import { ModuleMetadata, Provider, Constructor } from './Types';
import { getModuleMetadata, isInjectable } from './Decorators';
import { getMetadata, getPropertyKeys } from './MetadataStorage';

export class Container {
  private providers: Map<Object, Provider>;
  private singletons: Map<Object, ESObject>;
  private module: Constructor;
  private resolutionStack: Set<Object>;

  constructor(module: Constructor) {
    this.module = module;
    this.providers = new Map<Object, Provider>();
    this.singletons = new Map<Object, ESObject>();
    this.resolutionStack = new Set<Object>();
    this.registerModule(module);
  }

  private registerModule(module: Constructor): void {
    const metadata: ModuleMetadata | undefined = getModuleMetadata(module);
    if (!metadata) {
      throw new Error('Class is not a module. Did you forget @Module()?');
    }

    if (metadata.imports) {
      for (let i = 0; i < metadata.imports.length; i++) {
        this.registerModule(metadata.imports[i]);
      }
    }

    if (metadata.providers) {
      for (let i = 0; i < metadata.providers.length; i++) {
        this.registerProvider(metadata.providers[i]);
      }
    }

    if (metadata.controllers) {
      for (let i = 0; i < metadata.controllers.length; i++) {
        this.registerProvider(metadata.controllers[i]);
      }
    }
  }

  private registerProvider(provider: Constructor | Provider): void {
    if (typeof provider === 'function') {
      const p: Provider = { provide: provider, useClass: provider };
      this.providers.set(provider, p);
    } else {
      this.providers.set(provider.provide, provider);
    }
  }

  resolve<T>(token: Constructor | string): T {
    if (this.resolutionStack.has(token)) {
      throw new Error('Circular dependency detected involving: ' + this.describeToken(token));
    }

    if (this.singletons.has(token)) {
      return this.singletons.get(token) as T;
    }

    const provider: Provider | undefined = (this.providers as ESObject).get(token) as Provider | undefined;
    if (!provider) {
      if (typeof token === 'function' && isInjectable(token)) {
        this.resolutionStack.add(token);
        try {
          return this.createInstance(token as Constructor);
        } finally {
          this.resolutionStack.delete(token);
        }
      }
      throw new Error('No provider found for: ' + this.describeToken(token));
    }

    this.resolutionStack.add(token);
    let instance: ESObject;
    try {
      if (provider.useValue !== undefined) {
        instance = provider.useValue;
      } else if (provider.useFactory) {
        const deps: ESObject[] = [];
        if (provider.inject) {
          for (let i = 0; i < provider.inject.length; i++) {
            deps.push(this.resolve(provider.inject[i] as Constructor));
          }
        }
        instance = provider.useFactory(...deps);
      } else if (provider.useClass) {
        instance = this.createInstance(provider.useClass as Constructor);
      } else {
        throw new Error('Invalid provider for: ' + this.describeToken(token));
      }
    } finally {
      this.resolutionStack.delete(token);
    }

    this.singletons.set(token, instance);
    return instance as T;
  }

  private createInstance<T>(ctor: Constructor): T {
    this.resolutionStack.add(ctor);
    try {
      const injectParams: ESObject[] = getMetadata('inject:params', ctor, '__ctor__') as ESObject[] || [];
      const args: ESObject[] = [];
      for (let i = 0; i < injectParams.length; i++) {
        const token: ESObject = injectParams[i];
        if (token) {
          args.push(this.resolve(token as Constructor));
        } else {
          args.push(undefined);
        }
      }

      const instance: ESObject = ReflectConstruct(ctor, args);

      const keys: string[] = getPropertyKeys(ctor);
      for (let i = 0; i < keys.length; i++) {
        const key: string = keys[i];
        const token: ESObject = getMetadata('inject:property', ctor, key);
        if (token) {
          (instance as ESObject)[key] = this.resolve(token as Constructor);
        }
      }

      this.singletons.set(ctor, instance);
      return instance as T;
    } finally {
      this.resolutionStack.delete(ctor);
    }
  }

  getControllers(): ESObject[] {
    const metadata: ModuleMetadata | undefined = getModuleMetadata(this.module);
    if (!metadata || !metadata.controllers) {
      return [];
    }
    const result: ESObject[] = [];
    for (let i = 0; i < metadata.controllers.length; i++) {
      result.push(this.resolve(metadata.controllers[i]));
    }
    return result;
  }

  getModule(): Constructor {
    return this.module;
  }

  private describeToken(token: Object): string {
    if (typeof token === 'function' && (token as ESObject).name) {
      return String((token as ESObject).name);
    }
    return String(token);
  }
}

function ReflectConstruct(ctor: Constructor, args: ESObject[]): ESObject {
  const ctorObj: ESObject = ctor as ESObject;
  const len: number = args.length;
  if (len === 0) {
    return new ctorObj();
  } else if (len === 1) {
    return new ctorObj(args[0]);
  } else if (len === 2) {
    return new ctorObj(args[0], args[1]);
  } else if (len === 3) {
    return new ctorObj(args[0], args[1], args[2]);
  } else if (len === 4) {
    return new ctorObj(args[0], args[1], args[2], args[3]);
  } else if (len === 5) {
    return new ctorObj(args[0], args[1], args[2], args[3], args[4]);
  } else if (len === 6) {
    return new ctorObj(args[0], args[1], args[2], args[3], args[4], args[5]);
  } else if (len === 7) {
    return new ctorObj(args[0], args[1], args[2], args[3], args[4], args[5], args[6]);
  } else if (len === 8) {
    return new ctorObj(args[0], args[1], args[2], args[3], args[4], args[5], args[6], args[7]);
  } else if (len === 9) {
    return new ctorObj(args[0], args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8]);
  } else if (len === 10) {
    return new ctorObj(args[0], args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8], args[9]);
  } else {
    throw new Error('Constructor argument count exceeds maximum supported (10): ' + (ctor as ESObject).name);
  }
}
