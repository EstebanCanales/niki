"use client";

import gsap from "gsap";
import { useLayoutEffect, useRef } from "react";
import type { ReactNode } from "react";

type ScrollBoxProps = {
  children?: ReactNode;
};

const NAV_MAX_WIDTH = 1180;
const NAV_GUTTER = 32;
const MOBILE_BREAKPOINT = 640;
const MOBILE_PANEL_GUTTER = 24;
const DESKTOP_PANEL_GUTTER = 32;

const clamp = (value: number, min = 0, max = 1) =>
  Math.min(max, Math.max(min, value));

const lerp = (start: number, end: number, progress: number) =>
  start + (end - start) * progress;

function initialPanelScale(viewportWidth: number) {
  const panelGutter =
    viewportWidth < MOBILE_BREAKPOINT
      ? MOBILE_PANEL_GUTTER
      : DESKTOP_PANEL_GUTTER;
  const panelWidth = Math.max(1, viewportWidth - panelGutter);
  const navbarWidth = Math.min(
    NAV_MAX_WIDTH,
    Math.max(1, viewportWidth - NAV_GUTTER),
  );

  return clamp(navbarWidth / panelWidth);
}

export default function ScrollBox({ children }: ScrollBoxProps) {
  const sectionRef = useRef<HTMLElement>(null);
  const panelRef = useRef<HTMLDivElement>(null);
  const contentRef = useRef<HTMLDivElement>(null);

  useLayoutEffect(() => {
    const section = sectionRef.current;
    const panel = panelRef.current;
    const content = contentRef.current;
    if (!section || !panel || !content) return;

    const reducedMotion = window.matchMedia(
      "(prefers-reduced-motion: reduce)",
    ).matches;

    if (reducedMotion) {
      gsap.set(panel, {
        scale: 1,
        borderRadius: 18,
        transformOrigin: "center center",
      });
      gsap.set(content, { opacity: 1 });
      return;
    }

    const startingScale = initialPanelScale(window.innerWidth);
    gsap.set(panel, {
      scale: startingScale,
      borderRadius: 28,
      transformOrigin: "center center",
    });
    gsap.set(content, { opacity: 0.72 });

    const scaleTo = gsap.quickTo(panel, "scale", {
      duration: 0.24,
      ease: "power2.out",
    });
    const radiusTo = gsap.quickTo(panel, "borderRadius", {
      duration: 0.24,
      ease: "power2.out",
    });
    const opacityTo = gsap.quickTo(content, "opacity", {
      duration: 0.2,
      ease: "power2.out",
    });

    let frame = 0;

    const applyProgress = () => {
      const scrollRange = Math.max(
        1,
        section.offsetHeight - window.innerHeight,
      );
      const progress = clamp(
        -section.getBoundingClientRect().top / scrollRange,
      );
      const initialScale = initialPanelScale(window.innerWidth);

      scaleTo(lerp(initialScale, 1, progress));
      radiusTo(lerp(28, 18, progress));
      opacityTo(lerp(0.72, 1, progress));
    };

    const requestUpdate = () => {
      if (frame) return;
      frame = window.requestAnimationFrame(() => {
        frame = 0;
        applyProgress();
      });
    };

    applyProgress();
    window.addEventListener("scroll", requestUpdate, { passive: true });
    window.addEventListener("resize", requestUpdate);

    return () => {
      if (frame) window.cancelAnimationFrame(frame);
      window.removeEventListener("scroll", requestUpdate);
      window.removeEventListener("resize", requestUpdate);
      gsap.killTweensOf([panel, content]);
    };
  }, []);

  return (
    <section
      ref={sectionRef}
      data-testid="scroll-box-section"
      className="relative h-[150svh] w-full bg-white motion-reduce:h-svh"
    >
      <div
        data-testid="scroll-box-stage"
        className="sticky top-0 h-svh w-full overflow-hidden bg-white"
      >
        <div
          ref={panelRef}
          data-testid="scroll-box-panel"
          className="absolute inset-3 overflow-hidden rounded-[28px] [will-change:transform,border-radius] sm:inset-4"
        >
          <div ref={contentRef} className="h-full w-full [will-change:opacity]">
            {children}
          </div>
        </div>
      </div>
    </section>
  );
}
