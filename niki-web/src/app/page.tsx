"use client";

import Image from "next/image";
import Link from "next/link";
import gsap from "gsap";
import { useEffect, useRef } from "react";
import LineWaves from "@/components/LineWaves";
import ScrollBox from "@/components/ScrollBox";
import { NikiOrb } from "@/components/landing/niki-orb";

const links = ["About", "Changelog", "Customers", "Pricing", "Blog", "Overview"];

export default function LandingPage() {
  const navRef = useRef<HTMLElement>(null);
  const expandedRef = useRef<HTMLDivElement>(null);
  const compactRef = useRef<HTMLDivElement>(null);
  const lastScroll = useRef(0);
  const collapsed = useRef(false);

  useEffect(() => {
    const onScroll = () => {
      const current = window.scrollY;
      const shouldCollapse = current > 100 && current > lastScroll.current + 8;
      const shouldExpand = current < 24 || current < lastScroll.current - 8;
      if (shouldCollapse || shouldExpand) {
        const compact = shouldCollapse && !shouldExpand;
        if (compact !== collapsed.current) {
          collapsed.current = compact;
          const nav = navRef.current;
          const expanded = expandedRef.current;
          const mini = compactRef.current;
          if (nav && expanded && mini) {
            gsap.killTweensOf([nav, expanded, mini]);
            const timeline = gsap.timeline({ defaults: { ease: "power3.out" } });
            timeline.to(nav, {
              width: compact ? 56 : "calc(100% - 32px)",
              height: compact ? 56 : 64,
              paddingLeft: compact ? 0 : 24,
              paddingRight: compact ? 0 : 24,
              borderRadius: 999,
              duration: 0.55,
            });
            timeline.to(expanded, { autoAlpha: compact ? 0 : 1, duration: 0.2 }, 0);
            timeline.to(mini, { autoAlpha: compact ? 1 : 0, scale: compact ? 1 : 0.86, duration: 0.3 }, compact ? 0.16 : 0);
          }
        }
      }
      lastScroll.current = current;
    };
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  return (
    <main className="min-h-screen bg-white text-[#111]">
      <header ref={navRef} className="fixed left-1/2 top-5 z-50 flex h-16 w-[calc(100%-32px)] max-w-[1180px] -translate-x-1/2 items-center overflow-hidden rounded-full border border-black/10 bg-white/95 px-4 shadow-[0_10px_35px_rgba(0,0,0,0.08)] backdrop-blur-xl sm:px-6">
        <div ref={expandedRef} className="flex w-full items-center">
          <Link className="flex shrink-0 items-center gap-2 font-semibold tracking-[-0.04em]" href="/" aria-label="Niki, inicio">
            <Image className="h-7 w-9 object-contain" src="/logo-niki.svg" alt="" width={42} height={28} priority />
            <span>Niki</span>
          </Link>
          <nav className="absolute left-1/2 hidden -translate-x-1/2 items-center gap-6 whitespace-nowrap text-xs font-medium text-black/60 lg:flex" aria-label="Navegación principal">
            {links.map((link) => <Link className="transition-colors hover:text-black" key={link} href={`#${link.toLowerCase()}`}>{link}</Link>)}
            <Link className="transition-colors hover:text-black" href="mailto:hola@niki.ai">Contact</Link>
          </nav>
          <div className="ml-auto flex items-center gap-4">
            <Link className="hidden text-xs font-medium text-black/65 transition-colors hover:text-black sm:inline" href="#waitlist">Join Waitlist</Link>
            <Link className="inline-flex h-9 items-center justify-center bg-black px-4 text-xs font-medium text-white transition-colors hover:bg-black/75" href="/login">Login</Link>
          </div>
        </div>
        <div ref={compactRef} className="pointer-events-none absolute left-1/2 top-1/2 flex -translate-x-1/2 -translate-y-1/2 scale-[.86] items-center opacity-0">
          <Image className="h-7 w-7 object-contain" src="/logo-niki.svg" alt="" width={42} height={28} />
        </div>
      </header>

      <section
        data-testid="landing-hero"
        className="relative min-h-svh overflow-hidden bg-white"
      >
        <LineWaves speed={0.1} innerLineCount={32} outerLineCount={36} warpIntensity={1} rotation={45} edgeFadeWidth={0} colorCycleSpeed={1} brightness={0.1} color1="#0a0a0a" color2="#0a0a0a" color3="#0a0a0a" enableMouseInteraction mouseInfluence={2} />
        <div className="pointer-events-none absolute inset-y-0 left-0 z-10 w-[52%] bg-gradient-to-r from-white via-white/95 to-transparent" aria-hidden="true" />
        <div className="relative z-20 mx-auto flex min-h-svh w-full max-w-[1180px] items-center px-8 pb-20 pt-32 sm:px-12 sm:pb-24 sm:pt-36 lg:px-16">
          <div className="max-w-xl">
            <div className="mb-7 inline-flex items-center gap-3 border border-black/10 bg-white/70 px-3 py-1.5 text-[10px] font-medium uppercase tracking-[0.2em] text-black/50 backdrop-blur-sm sm:mb-8"><span className="text-black/80">NIKI</span><span className="h-3 w-px bg-black/15" aria-hidden="true" /><span>PERSONAL AI FOR MAC</span></div>
            <h1 className="max-w-lg text-5xl font-medium leading-[0.98] tracking-[-0.065em] text-[#0a0a0a] sm:text-6xl lg:text-7xl">Tu Mac, ahora<br />te entiende.</h1>
            <p className="mt-7 max-w-md text-base leading-7 text-black/55 sm:text-lg sm:leading-8">Un agente personal que conversa contigo, recuerda lo importante y convierte tus ideas en acciones.</p>
            <div className="mt-9 flex flex-wrap items-center gap-3"><Link className="inline-flex h-11 items-center justify-center bg-[#0a0a0a] px-5 text-sm font-medium text-white transition-transform hover:-translate-y-0.5" href="#waitlist">Probar Niki</Link><Link className="inline-flex h-11 items-center justify-center border border-black/15 bg-white/60 px-5 text-sm font-medium text-[#0a0a0a] backdrop-blur-sm transition-colors hover:bg-white" href="#waitlist">Join Waitlist</Link></div>
          </div>
        </div>
        <div className="pointer-events-none absolute inset-x-0 bottom-0 z-10 h-1/3 bg-gradient-to-t from-white via-white/85 to-transparent" aria-hidden="true" />
      </section>

      <div
        data-testid="scroll-transition-spacer"
        aria-hidden="true"
        className="h-16 bg-white sm:h-20"
      />

      <ScrollBox>
        <div className="relative h-full w-full bg-[#0a0a0a] text-white">
          <div className="absolute inset-0 bg-[radial-gradient(circle_at_78%_14%,rgba(255,255,255,0.16),transparent_25%),radial-gradient(circle_at_18%_92%,rgba(255,255,255,0.07),transparent_30%),linear-gradient(135deg,#080808,#181818)]" />
          <div className="absolute inset-0 opacity-[0.16] [background-image:linear-gradient(rgba(255,255,255,0.1)_1px,transparent_1px),linear-gradient(90deg,rgba(255,255,255,0.1)_1px,transparent_1px)] [background-size:56px_56px]" />

          <div className="relative z-10 flex h-full flex-col justify-between p-6 sm:p-10 lg:p-14">
            <div className="flex items-center justify-between gap-6 text-[10px] font-medium uppercase tracking-[0.2em] text-white/45">
              <span>Niki / Personal context</span>
              <span className="flex items-center gap-2">
                <i className="h-1.5 w-1.5 rounded-full bg-emerald-300 shadow-[0_0_12px_rgba(110,231,183,0.8)]" />
                Ready
              </span>
            </div>

            <div className="grid items-end gap-8 lg:grid-cols-[1fr_auto]">
              <div>
                <p className="max-w-3xl text-[clamp(2.25rem,5.4vw,5.25rem)] font-medium leading-[0.94] tracking-[-0.06em]">
                  Todo lo importante,
                  <br />
                  justo donde lo dejaste.
                </p>
                <p className="mt-5 max-w-lg text-sm leading-6 text-white/55 sm:mt-6 sm:text-base sm:leading-7">
                  Niki mantiene el hilo entre conversaciones, ideas y acciones
                  sin convertir tu escritorio en otra herramienta complicada.
                </p>
              </div>

              <div className="hidden w-72 rounded-2xl border border-white/10 bg-white/[0.04] p-5 shadow-[0_18px_60px_rgba(0,0,0,0.22)] backdrop-blur-sm lg:block">
                <div className="flex items-start justify-between gap-5">
                  <div>
                    <p className="text-[10px] uppercase tracking-[0.18em] text-white/35">
                      Ahora
                    </p>
                    <p className="mt-2 text-xs text-white/48">Integrando contexto</p>
                  </div>
                  <span className="grid h-20 w-20 shrink-0 place-items-center rounded-full border border-white/10 bg-black/25 shadow-[0_0_42px_rgba(255,255,255,0.06)]">
                    <NikiOrb className="block" size={64} speed={0.75} state="weaving" />
                  </span>
                </div>
                <p className="mt-4 text-sm leading-6 text-white/75">
                  Preparando el resumen del proyecto y tus próximos pasos.
                </p>
                <div className="mt-6 h-px bg-white/10" />
                <p className="mt-4 text-xs text-white/35">
                  Contexto privado · En tu Mac
                </p>
              </div>
            </div>
          </div>
        </div>
      </ScrollBox>
    </main>
  );
}
