(function () {
  var root = document.documentElement;
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  function setLang(lang) {
    root.lang = lang;
    root.dir = lang === "en" ? "ltr" : "rtl";
    document.querySelectorAll("[data-lang]").forEach(function (btn) {
      btn.setAttribute("aria-pressed", btn.getAttribute("data-lang") === lang ? "true" : "false");
    });
  }

  setLang(root.lang || "ckb");

  document.querySelectorAll("[data-lang]").forEach(function (btn) {
    btn.addEventListener("click", function () {
      setLang(btn.getAttribute("data-lang") || "ckb");
    });
  });

  document.querySelectorAll("video").forEach(function (clip) {
    if (reduce) {
      clip.pause();
      clip.removeAttribute("autoplay");
      return;
    }
    var ready = clip.play();
    if (ready && ready.catch) ready.catch(function () {});
  });

  if (reduce || !window.gsap || !window.ScrollTrigger) return;

  gsap.registerPlugin(ScrollTrigger);

  var lenis = window.Lenis
    ? new Lenis({ lerp: 0.085, smoothWheel: true })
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
    var xTo = gsap.quickTo(orb, "x", { duration: 0.7, ease: "power3.out" });
    var yTo = gsap.quickTo(orb, "y", { duration: 0.7, ease: "power3.out" });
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

  var opener = document.querySelector(".opener");
  if (opener) {
    gsap.timeline({
      scrollTrigger: {
        trigger: opener,
        start: "top top",
        end: "+=140%",
        pin: true,
        scrub: 0.6,
      },
    })
      .to(".iris-core", { scale: 7, ease: "none" }, 0)
      .to(".iris-ring", { rotation: 90, scale: 1.5, ease: "none" }, 0)
      .to(".iris-ring-2", { rotation: -140, scale: 1.35, ease: "none" }, 0)
      .to(".iris-logo", { autoAlpha: 0, ease: "none" }, 0.2)
      .to(".opener-copy", { y: -90, autoAlpha: 0, ease: "none" }, 0)
      .to(".wash-b", { opacity: 1, ease: "none" }, 0.15);
  }

  var tour = document.querySelector(".tour");
  var track = document.querySelector(".tour-track");
  if (tour && track) {
    gsap.to(track, {
      x: function () {
        var distance = Math.max(0, track.scrollWidth - window.innerWidth + 80);
        return root.dir === "rtl" ? distance : -distance;
      },
      ease: "none",
      scrollTrigger: {
        trigger: tour,
        start: "top top",
        end: function () {
          return "+=" + Math.max(0, track.scrollWidth - window.innerWidth + 80);
        },
        pin: true,
        scrub: 0.45,
        invalidateOnRefresh: true,
        onUpdate: function () {
          var mid = window.innerWidth / 2;
          track.querySelectorAll(".bubble").forEach(function (bubble) {
            var box = bubble.getBoundingClientRect();
            var center = box.left + box.width / 2;
            var dist = Math.min(1, Math.abs(center - mid) / (window.innerWidth * 0.55));
            gsap.set(bubble, { scale: 1.06 - dist * 0.24 });
          });
        },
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
        scrub: true,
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
        scrub: true,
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

  ScrollTrigger.create({
    start: 0,
    end: "max",
    onUpdate: function () {
      var current = null;
      document.querySelectorAll(".frame").forEach(function (section) {
        var box = section.getBoundingClientRect();
        if (box.top < window.innerHeight * 0.45 && box.bottom > window.innerHeight * 0.35) {
          current = section.id;
        }
      });
      dots.forEach(function (link) {
        var on = link.getAttribute("href") === "#" + current;
        if (on) link.setAttribute("aria-current", "true");
        else link.removeAttribute("aria-current");
      });
    },
  });
})();
