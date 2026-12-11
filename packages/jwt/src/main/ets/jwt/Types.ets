export interface JwtSignOptions {
  expiresIn?: number;
  issuer?: string;
  audience?: string;
  subject?: string;
}

export interface JwtVerifyOptions {
  issuer?: string;
  audience?: string;
  clockTolerance?: number;
}

export interface JwtPayload {
  sub?: string;
  iss?: string;
  aud?: string;
  exp?: number;
  iat?: number;
  jti?: string;
  nbf?: number;
  roles?: string[];
}
