"use client";

import { useState } from "react";

import { NIKI_ORB_STATES, NikiOrb, type NikiOrbState } from "./niki-orb";

export function ProductDemo() {
  const [activeState, setActiveState] = useState<NikiOrbState>("breathing");
  const activeMoment =
    NIKI_ORB_STATES.find((moment) => moment.state === activeState) ?? NIKI_ORB_STATES[7];

  return (
    <section
      aria-label="Presencia de Niki"
      className="relative isolate overflow-hidden rounded-[2rem] border border-white/10 bg-[#090909] p-5 text-white shadow-[0_32px_90px_rgba(0,0,0,0.3)] sm:p-7"
      data-plane="presence"
      data-presence-state={activeMoment.state}
    >
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 -z-10 bg-[radial-gradient(circle_at_50%_28%,rgba(255,255,255,0.11),transparent_25%),linear-gradient(145deg,#111_0%,#070707_70%)]"
      />
      <div
        aria-hidden="true"
        className="absolute left-1/2 top-3 h-1.5 w-14 -translate-x-1/2 rounded-full border border-white/8 bg-black/70 shadow-[0_3px_14px_rgba(0,0,0,0.7)]"
        data-notch
      />

      <div className="flex items-center justify-between gap-4">
        <p className="flex items-center gap-2 text-[10px] font-medium uppercase tracking-[0.2em] text-white/45">
          <span className="h-1.5 w-1.5 rounded-full bg-white/80 shadow-[0_0_12px_rgba(255,255,255,0.5)]" />
          Presencia activa
        </p>
        <p className="text-[10px] uppercase tracking-[0.2em] text-white/30">9 acciones</p>
      </div>

      <div className="flex min-h-[18rem] flex-col items-center justify-center px-4 py-10 text-center sm:min-h-[20rem] sm:py-12">
        <div className="grid h-28 w-28 place-items-center rounded-full border border-white/10 bg-white/[0.035] shadow-[0_0_70px_rgba(255,255,255,0.08)]">
          <NikiOrb size={64} state={activeMoment.state} />
        </div>

        <div
          aria-atomic="true"
          aria-live="polite"
          className="mt-8 flex min-h-20 max-w-md flex-col items-center"
          role="status"
        >
          <span className="text-xs font-medium uppercase tracking-[0.18em] text-white/40">
            {activeMoment.label}
          </span>
          <p className="mt-3 text-balance text-base leading-7 text-white/78 sm:text-lg">
            {activeMoment.description}
          </p>
        </div>
      </div>

      <div
        aria-label="Estados de Niki"
        className="grid grid-cols-3 gap-1.5 sm:gap-2"
        role="group"
      >
        {NIKI_ORB_STATES.map((moment) => {
          const active = activeState === moment.state;

          return (
            <button
              aria-pressed={active}
              className={`min-h-11 rounded-xl border px-2.5 py-2 text-[11px] font-medium transition duration-200 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-white/70 sm:text-xs ${
                active
                  ? "border-white/30 bg-white text-black shadow-[0_8px_24px_rgba(255,255,255,0.1)]"
                  : "border-white/8 bg-white/[0.025] text-white/48 hover:border-white/18 hover:bg-white/[0.06] hover:text-white/85"
              }`}
              key={moment.state}
              onClick={() => setActiveState(moment.state)}
              type="button"
            >
              {moment.action}
            </button>
          );
        })}
      </div>
    </section>
  );
}
