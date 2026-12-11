const metadataMap: WeakMap<Object, Map<string, Map<string, ESObject>>> = new WeakMap();

export function defineMetadata(key: string, value: ESObject, target: Object, propertyKey?: string): void {
  if (!metadataMap.has(target)) {
    metadataMap.set(target, new Map());
  }
  const targetMeta: Map<string, Map<string, ESObject>> = metadataMap.get(target)!;
  const propKey: string = propertyKey ?? '__class__';
  if (!targetMeta.has(propKey)) {
    targetMeta.set(propKey, new Map());
  }
  targetMeta.get(propKey)!.set(key, value);
}

export function getMetadata(key: string, target: Object, propertyKey?: string): ESObject {
  const targetMeta: Map<string, Map<string, ESObject>> | undefined = metadataMap.get(target);
  if (!targetMeta) {
    return undefined;
  }
  const propKey: string = propertyKey ?? '__class__';
  const propMeta: Map<string, ESObject> | undefined = targetMeta.get(propKey);
  if (!propMeta) {
    return undefined;
  }
  return propMeta.get(key);
}

export function hasMetadata(key: string, target: Object, propertyKey?: string): boolean {
  return getMetadata(key, target, propertyKey) !== undefined;
}

export function getPropertyKeys(target: Object): Array<string> {
  const targetMeta: Map<string, Map<string, ESObject>> | undefined = metadataMap.get(target);
  if (!targetMeta) {
    return [];
  }
  const result: Array<string> = [];
  targetMeta.forEach((value: Map<string, ESObject>, key: string) => {
    if (key !== '__class__') {
      result.push(key);
    }
  });
  return result;
}
