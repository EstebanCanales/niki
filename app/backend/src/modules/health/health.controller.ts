import { Controller, Get, Inject } from "@nestjs/common";

import { HealthService } from "./health.service";

@Controller()
export class HealthController {
  constructor(@Inject(HealthService) private readonly healthService: HealthService) {}

  /** Única ruta pública: no expone configuración, solo que el proceso responde. */
  @Get("livez")
  live() {
    return { ok: true, service: "niki-core-backend" };
  }

  @Get("internal/health")
  getHealth() {
    return this.healthService.status();
  }
}
