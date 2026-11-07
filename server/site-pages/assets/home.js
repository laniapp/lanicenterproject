(function () {
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  document.querySelectorAll("video").forEach(function (clip) {
    if (reduce) return;
    var ready = clip.play();
    if (ready && ready.catch) ready.catch(function () {});
  });

  if (reduce || !window.gsap || !window.ScrollTrigger) return;

  gsap.registerPlugin(ScrollTrigger);

  var lenis = window.Lenis
    ? new Lenis({ lerp: 0.12, smoothWheel: true })
    : null;
  if (lenis) {
    lenis.on("scroll", ScrollTrigger.update);
    gsap.ticker.add(function (time) {
      lenis.raf(time * 1000);
    });
    gsap.ticker.lagSmoothing(0);
  }

  var orb = document.querySelector(".pointer-orb");
  if (orb && window.matchMedia("(pointer: fine)").matches) {
    gsap.set(orb, { opacity: 1 });
    var xTo = gsap.quickTo(orb, "x", { duration: 0.35, ease: "power3.out" });
    var yTo = gsap.quickTo(orb, "y", { duration: 0.35, ease: "power3.out" });
    window.addEventListener("pointermove", function (event) {
      xTo(event.clientX);
      yTo(event.clientY);
    });
  }

  var line = document.querySelector(".scroll-line span");
  if (line) {
    ScrollTrigger.create({
      start: 0,
      end: "max",
      onUpdate: function (self) {
        gsap.set(line, { scaleX: self.progress });
      },
    });
  }

  var stage = document.querySelector(".stage");
  if (stage) {
    gsap.fromTo(stage, { rotateX: 14 }, {
      rotateX: 0,
      ease: "none",
      scrollTrigger: {
        trigger: ".opener",
        start: "top bottom",
        end: "center center",
        scrub: 0.2,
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
        scrub: 0.2,
      },
    });
  }

  gsap.utils.toArray(".pop").forEach(function (el) {
    gsap.fromTo(el, { y: 48, autoAlpha: 0, scale: 0.92 }, {
      y: 0,
      autoAlpha: 1,
      scale: 1,
      ease: "none",
      scrollTrigger: {
        trigger: el,
        start: "top 88%",
        end: "top 58%",
        scrub: 0.2,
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
      if (lenis) lenis.scrollTo(target, { offset: 0 });
      else target.scrollIntoView();
    });
  });

  requestAnimationFrame(function () {
    ScrollTrigger.refresh();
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
})();
