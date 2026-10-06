"use client";

import { ThinkingOrb } from "thinking-orbs";
import type { OrbSize, OrbState } from "thinking-orbs";

export type NikiOrbState = OrbState;
export type NikiOrbSize = OrbSize;

export type NikiOrbMeta = {
  state: NikiOrbState;
  label: string;
  action: string;
  description: string;
  ariaLabel: string;
};

export const NIKI_ORB_STATES: readonly NikiOrbMeta[] = [
  {
    state: "working",
    label: "Trabajando",
    action: "Trabajar",
    description: "Ejecuta herramientas y acciones.",
    ariaLabel: "Niki está trabajando",
  },
  {
    state: "searching",
    label: "Buscando",
    action: "Buscar",
    description: "Busca en web, archivos y fuentes.",
    ariaLabel: "Niki está buscando",
  },
  {
    state: "solving",
    label: "Pensando",
    action: "Pensar",
    description: "Razona y organiza un plan.",
    ariaLabel: "Niki está pensando",
  },
  {
    state: "listening",
    label: "Escuchando",
    action: "Escuchar",
    description: "Recibe tu voz y mantiene el turno abierto.",
    ariaLabel: "Niki está escuchando",
  },
  {
    state: "connecting",
    label: "Conectando",
    action: "Conectar",
    description: "Conecta y sincroniza servicios.",
    ariaLabel: "Niki está conectando",
  },
  {
    state: "weaving",
    label: "Integrando",
    action: "Integrar",
    description: "Une memoria, contexto y resultados.",
    ariaLabel: "Niki está integrando",
  },
  {
    state: "composing",
    label: "Respondiendo",
    action: "Responder",
    description: "Redacta o pronuncia la respuesta.",
    ariaLabel: "Niki está respondiendo",
  },
  {
    state: "breathing",
    label: "Disponible",
    action: "Disponible",
    description: "Espera disponible para una petición.",
    ariaLabel: "Niki está disponible",
  },
  {
    state: "shaping",
    label: "Finalizando",
    action: "Finalizar",
    description: "Cierra y presenta el resultado.",
    ariaLabel: "Niki está finalizando",
  },
];

type NikiOrbProps = {
  className?: string;
  paused?: boolean;
  size?: NikiOrbSize;
  speed?: number;
  state?: NikiOrbState;
};

export function NikiOrb({
  className,
  paused = false,
  size = 64,
  speed = 1,
  state = "breathing",
}: NikiOrbProps) {
  const meta = NIKI_ORB_STATES.find((entry) => entry.state === state) ?? NIKI_ORB_STATES[7];

  return (
    <ThinkingOrb
      aria-label={meta.ariaLabel}
      className={className}
      data-state={state}
      paused={paused}
      size={size}
      speed={speed}
      state={state}
      theme="dark"
    />
  );
}
