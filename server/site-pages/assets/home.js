(function () {
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  document.querySelectorAll("video").forEach(function (clip) {
    if (reduce) return;
    clip.muted = true;
    clip.playsInline = true;
    var ready = clip.play();
    if (ready && ready.catch) ready.catch(function () {});
  });

  function startMarquee(track, speed) {
    if (!track || reduce) return;
    var sets = track.querySelectorAll(".loop-set");
    if (sets.length < 2) return;
    while (sets.length < 3) {
      track.appendChild(sets[0].cloneNode(true));
      sets = track.querySelectorAll(".loop-set");
    }
    track.classList.add("js-marquee");
    var x = 0;
    var last = performance.now();
    var setWidth = 0;
    function measure() {
      setWidth = sets[0].getBoundingClientRect().width;
    }
    measure();
    window.addEventListener("resize", measure);
    function tick(now) {
      var dt = Math.min(40, now - last);
      last = now;
      if (setWidth > 1) {
        x -= (speed * dt) / 1000;
        // Wrap by exact set width so the seam never shows.
        while (x <= -setWidth) x += setWidth;
        track.style.transform = "translate3d(" + x.toFixed(2) + "px,0,0)";
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  }

  document.querySelectorAll(".marquee-track").forEach(function (track) {
    startMarquee(track, 40);
  });
  document.querySelectorAll(".partner-track").forEach(function (track) {
    startMarquee(track, 34);
  });

  if (reduce || !window.gsap || !window.ScrollTrigger) return;

  gsap.registerPlugin(ScrollTrigger);
  // Native scroll only — Lenis + pin/scrub was causing cuts and lag.
  gsap.ticker.lagSmoothing(1000, 16);

  var orb = document.querySelector(".pointer-orb");
  if (orb && window.matchMedia("(pointer: fine)").matches) {
    gsap.set(orb, { opacity: 1 });
    var xTo = gsap.quickTo(orb, "x", { duration: 0.32, ease: "power3.out" });
    var yTo = gsap.quickTo(orb, "y", { duration: 0.32, ease: "power3.out" });
    window.addEventListener("pointermove", function (event) {
      xTo(event.clientX);
      yTo(event.clientY);
    }, { passive: true });
  }

  var line = document.querySelector(".scroll-line span");
  if (line) {
    ScrollTrigger.create({
      start: 0,
      end: "max",
      onUpdate: function (self) {
        line.style.transform = "scaleX(" + self.progress + ")";
      },
    });
  }

  var tour = document.querySelector(".tour");
  var track = document.querySelector(".tour-track");
  if (tour && track) {
    function shiftToCenter(bubble) {
      var x = parseFloat(gsap.getProperty(track, "x")) || 0;
      var rect = bubble.getBoundingClientRect();
      var layoutCenter = rect.left - x + rect.width / 2;
      return window.innerWidth / 2 - layoutCenter;
    }
    gsap.fromTo(track, {
      x: function () {
        var first = track.querySelector(".bubble");
        return first ? shiftToCenter(first) : 0;
      },
    }, {
      x: function () {
        var bubbles = track.querySelectorAll(".bubble");
        var last = bubbles[bubbles.length - 1];
        return last ? shiftToCenter(last) : 0;
      },
      ease: "none",
      scrollTrigger: {
        trigger: tour,
        start: "top top",
        end: function () {
          var bubbles = track.querySelectorAll(".bubble");
          var first = bubbles[0];
          var last = bubbles[bubbles.length - 1];
          if (!first || !last) return "+=0";
          var travel = Math.abs(shiftToCenter(last) - shiftToCenter(first));
          return "+=" + Math.max(travel, 1);
        },
        pin: true,
        scrub: 0.35,
        invalidateOnRefresh: true,
        anticipatePin: 1,
        fastScrollEnd: true,
        preventOverlaps: true,
      },
    });
  }

  var ring = document.querySelector(".ring");
  if (ring) {
    gsap.fromTo(ring, { "--spin": 0 }, {
      "--spin": 360,
      ease: "none",
      scrollTrigger: {
        trigger: ".pay",
        start: "top bottom",
        end: "bottom top",
        scrub: 0.4,
      },
    });
  }

  gsap.utils.toArray(".pop").forEach(function (el) {
    gsap.fromTo(el, { y: 28, autoAlpha: 0 }, {
      y: 0,
      autoAlpha: 1,
      ease: "power2.out",
      duration: 0.55,
      scrollTrigger: {
        trigger: el,
        start: "top 88%",
        toggleActions: "play none none none",
      },
    });
  });

  var dots = document.querySelectorAll(".dots a");
  dots.forEach(function (link) {
    link.addEventListener("click", function (event) {
      var id = link.getAttribute("href");
      var target = id ? document.querySelector(id) : null;
      if (!target) return;
      event.preventDefault();
      target.scrollIntoView({ behavior: "smooth" });
    });
  });

  document.querySelectorAll(".frame").forEach(function (section) {
    ScrollTrigger.create({
      trigger: section,
      start: "top center",
      end: "bottom center",
      onToggle: function (self) {
        if (!self.isActive) return;
        dots.forEach(function (link) {
          var on = link.getAttribute("href") === "#" + section.id;
          if (on) link.setAttribute("aria-current", "true");
          else link.removeAttribute("aria-current");
        });
      },
    });
  });

  window.addEventListener("load", function () {
    ScrollTrigger.refresh();
  });
  requestAnimationFrame(function () {
    ScrollTrigger.refresh();
  });
})();
