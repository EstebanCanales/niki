import { Inject, Injectable, Logger, type NestMiddleware } from "@nestjs/common";
import type { NextFunction, Request, Response } from "express";

import { AppConfigService } from "../modules/common/app-config.service";
import { isTrustedOrigin } from "../modules/common/request-context";
import { safeEqual } from "./local-api-key";

/**
 * Una sola puerta para todo el backend.
 *
 * Antes cada ruta decidía sola si pedía clave y si miraba el Origin, y varias se olvidaban
 * (runtime/config, approvals/respond, mcp/server, identidad/modo, cara/olvidar, todo
 * agent/*). Con el backend escuchando en localhost y CORS abierto, eso dejaba que una
 * página web cualquiera aprobara acciones pendientes o cambiara a dónde se manda la charla.
 *
 * Reglas, en orden:
 *   1. OPTIONS pasa (preflight de CORS; CORS ya solo responde a orígenes locales).
 *   2. Un Origin web externo se rechaza siempre, en cualquier ruta.
 *   3. Sin clave válida no se entra, salvo a `GET /livez`, que solo dice "estoy vivo"
 *      (sirve para distinguir "backend caído" de "clave incorrecta").
 *      La clave va en `x-niki-api-key` (o `x-internal-api-key` con la clave interna).
 *      Solo `GET /runtime/events` acepta `?apiKey=`, porque EventSource no manda headers.
 */
const PUBLIC_ROUTES = new Set(["GET /livez"]);
const QUERY_KEY_ROUTES = new Set(["GET /runtime/events"]);

export function routeKey(req: Request): string {
  const path = (req.originalUrl || req.url || "/").split("?")[0].replace(/\/+$/, "") || "/";
  return `${req.method.toUpperCase()} ${path}`;
}

export function isRequestAuthorized(
  req: Request,
  keys: { wrapperApiKey: string; internalApiKey: string },
): boolean {
  const headerKey = String(req.headers["x-niki-api-key"] ?? "").trim();
  const internalKey = String(req.headers["x-internal-api-key"] ?? "").trim();
  if (safeEqual(headerKey, keys.wrapperApiKey)) return true;
  if (safeEqual(internalKey, keys.internalApiKey)) return true;
  if (QUERY_KEY_ROUTES.has(routeKey(req))) {
    const queryKey = String((req.query as Record<string, unknown>)?.apiKey ?? "").trim();
    if (safeEqual(queryKey, keys.wrapperApiKey)) return true;
  }
  return false;
}

@Injectable()
export class LocalSecurityMiddleware implements NestMiddleware {
  private readonly logger = new Logger("Security");

  constructor(@Inject(AppConfigService) private readonly config: AppConfigService) {}

  use(req: Request, res: Response, next: NextFunction) {
    if (req.method === "OPTIONS") return next();

    if (!isTrustedOrigin(req)) {
      this.logger.warn(`origen rechazado: ${String(req.headers.origin)} -> ${routeKey(req)}`);
      res.status(403).json({ ok: false, error: "cross-origin request blocked" });
      return;
    }

    if (PUBLIC_ROUTES.has(routeKey(req))) return next();

    const { wrapperApiKey, internalApiKey } = this.config.get();
    if (!isRequestAuthorized(req, { wrapperApiKey, internalApiKey })) {
      res.status(401).json({
        ok: false,
        error: "missing or invalid api key",
        hint: "La clave local está en app/backend/.niki/api-key; mandala en el header x-niki-api-key.",
      });
      return;
    }
    next();
  }
}
