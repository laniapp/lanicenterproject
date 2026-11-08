(function () {
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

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

  var video = document.getElementById("story-video");
  var story = document.querySelector(".story");
  var pin = document.querySelector(".story-pin");
  var beats = Array.prototype.slice.call(document.querySelectorAll(".story-beat"));
  var dots = Array.prototype.slice.call(document.querySelectorAll(".dots a"));
  var line = document.querySelector(".scroll-line span");
  var stepCount = Math.max(beats.length, 1);

  function setBeat(progress) {
    var pos = progress * (stepCount - 1);
    var active = Math.round(pos);
    beats.forEach(function (beat, i) {
      var d = Math.abs(pos - i);
      var on = d < 0.72;
      var strength = on ? Math.max(0, 1 - d / 0.72) : 0;
      beat.style.opacity = String(strength);
      beat.style.transform = "translate3d(0," + ((1 - strength) * 18).toFixed(1) + "px,0)";
      beat.style.pointerEvents = strength > 0.55 ? "auto" : "none";
      beat.classList.toggle("is-on", i === active);
    });
    dots.forEach(function (link, i) {
      var step = Number(link.getAttribute("data-step"));
      if (step === active) link.setAttribute("aria-current", "true");
      else link.removeAttribute("aria-current");
    });
    if (line) line.style.transform = "scaleX(" + progress + ")";
  }

  function seekVideo(progress) {
    if (!video || !video.duration || !isFinite(video.duration)) return;
    var t = progress * Math.max(0, video.duration - 0.04);
    if (Math.abs((video.currentTime || 0) - t) > 0.01) {
      try { video.currentTime = t; } catch (_) {}
    }
  }

  if (reduce) {
    setBeat(0);
    if (video) {
      video.removeAttribute("autoplay");
      video.pause();
    }
    return;
  }

  if (video) {
    video.muted = true;
    video.playsInline = true;
    video.loop = false;
    video.pause();
    // Prime decode so scrub seeks stay responsive.
    var prime = video.play();
    if (prime && prime.then) {
      prime.then(function () {
        video.pause();
        video.currentTime = 0;
      }).catch(function () {});
    }
  }

  if (!window.gsap || !window.ScrollTrigger || !story || !pin) {
    setBeat(0);
    return;
  }

  gsap.registerPlugin(ScrollTrigger);
  gsap.ticker.lagSmoothing(500, 33);

  var targetProgress = 0;
  var renderProgress = 0;
  var raf = 0;

  function render() {
    raf = 0;
    // Ease the video toward scroll so fast wheel flicks stay smooth.
    renderProgress += (targetProgress - renderProgress) * 0.18;
    if (Math.abs(targetProgress - renderProgress) < 0.0004) renderProgress = targetProgress;
    setBeat(renderProgress);
    seekVideo(renderProgress);
    if (renderProgress !== targetProgress) raf = requestAnimationFrame(render);
  }

  function onProgress(progress) {
    targetProgress = Math.max(0, Math.min(1, progress));
    if (!raf) raf = requestAnimationFrame(render);
  }

  ScrollTrigger.create({
    trigger: story,
    start: "top top",
    end: function () {
      return "+=" + Math.round(window.innerHeight * (stepCount * 1.15));
    },
    pin: pin,
    scrub: true,
    anticipatePin: 1,
    invalidateOnRefresh: true,
    onUpdate: function (self) {
      onProgress(self.progress);
    },
  });

  dots.forEach(function (link) {
    link.addEventListener("click", function (event) {
      event.preventDefault();
      var step = Number(link.getAttribute("data-step") || 0);
      var st = ScrollTrigger.getAll().find(function (item) {
        return item.trigger === story;
      });
      if (!st) return;
      var y = st.start + ((st.end - st.start) * (step / Math.max(1, stepCount - 1)));
      window.scrollTo({ top: y, behavior: "smooth" });
    });
  });

  function ready() {
    ScrollTrigger.refresh();
    var st = ScrollTrigger.getAll().find(function (item) {
      return item.trigger === story;
    });
    onProgress(st ? st.progress : 0);
  }

  if (video) {
    if (video.readyState >= 1) ready();
    else video.addEventListener("loadedmetadata", ready, { once: true });
  }
  window.addEventListener("load", function () {
    ScrollTrigger.refresh();
  });
  requestAnimationFrame(ready);
})();
