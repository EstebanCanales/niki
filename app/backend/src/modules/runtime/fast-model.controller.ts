import { BadRequestException, Body, Controller, Get, Inject, Put } from "@nestjs/common";

import { MODELO_RAPIDO_POR_DEFECTO, NikiVoiceRuntimeService } from "./niki-voice-runtime.service";

/**
 * El modelo de la ruta rápida (voz y preguntas simples de texto). Se cambia desde
 * Ajustes en la ventana; el modelo principal del agente sigue en `/agent/model`.
 */
@Controller("agent/fast-model")
export class FastModelController {
  constructor(
    @Inject(NikiVoiceRuntimeService)
    private readonly rapida: NikiVoiceRuntimeService,
  ) {}

  @Get()
  get() {
    return {
      ok: true,
      model: this.rapida.modeloRapido(),
      default: MODELO_RAPIDO_POR_DEFECTO,
      enabled: this.rapida.isEnabled(),
    };
  }

  @Put()
  set(@Body() body: { model?: string }) {
    if (!this.rapida.cambiarModeloRapido(String(body?.model ?? ""))) {
      throw new BadRequestException("Ese nombre de modelo no es válido.");
    }
    return { ok: true, model: this.rapida.modeloRapido() };
  }
}
