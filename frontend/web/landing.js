(() => {
  const ROLE_DATA = {
    patient: {
      badge: 'Patient Portal',
      title: 'Calm health companion from booking to recovery',
      desc: 'Manage appointments, QR ER check-ins, multilingual voice guidance, unified health timelines, medical report extraction, and consented family updates.',
      points: [
        'Free & paid specialist directory with Razorpay/wallet checkout',
        'Unified chronological timeline of consults, lab reports, and ER visits',
        'Granular family access sharing with instant consent revocation',
      ],
      loginHref: '/app#/login?role=patient',
      loginLabel: 'Open Patient Login →',
      createHref: '/app#/start',
      createLabel: 'Create Account',
      img: 'landing-assets/screens/patient-dashboard.png',
      alt: 'ConsultOne AI Patient Dashboard screenshot',
    },
    family: {
      badge: 'Family Care Portal',
      title: 'Consent-governed care updates & private nurse messaging',
      desc: 'Invited family caregivers view only explicitly permitted patient timelines, appointments, lab summaries, and private assigned-nurse updates.',
      points: [
        'Invite-code or link registration with dedicated family credentials',
        'Enforced backend permissions that immediately stop on consent revocation',
        'Direct participation inside the patient’s 1-to-1 nurse care conversation',
      ],
      loginHref: '/app#/login?role=family',
      loginLabel: 'Open Family Login →',
      createHref: '/app#/family-invite',
      createLabel: 'Accept Family Invite',
      img: 'landing-assets/screens/patient-dashboard.png',
      alt: 'ConsultOne AI Patient and Consented Family Portal screenshot',
    },
    nurse: {
      badge: 'Nurse Station',
      title: 'Real-time ER queue, vitals & SLA escalations',
      desc: 'Triage waiting patients, acknowledge CareLoop assessments, log vitals, manage assigned patient care chats, and submit doctor handoffs.',
      points: [
        'Prioritized ER waiting queue synced with QR patient check-ins',
        'Private 1-to-1 assigned patient conversations & structured nursing records',
        'Targeted Nurse-to-Doctor clinical handoffs with post-discharge monitoring',
      ],
      loginHref: '/app#/login?role=nurse',
      loginLabel: 'Open Nurse Login →',
      createHref: '/app#/start',
      createLabel: 'Create Account',
      img: 'landing-assets/screens/nurse-dashboard.png',
      alt: 'ConsultOne AI Nurse Operations Dashboard screenshot',
    },
    doctor: {
      badge: 'Doctor Workspace',
      title: 'Unified clinical timeline, handoffs & AI copilot',
      desc: 'Review active emergency and normal consultations, inspect historical lab comparisons, acknowledge nurse handoffs, and respond with prescriptions.',
      points: [
        'Patient-context AI Copilot grounded in verified history and reports',
        'Targeted Nurse-to-Doctor handoff inbox requiring clinician verification',
        'Instant consultation workspace with prescription upload and masked calling',
      ],
      loginHref: '/app#/login?role=doctor',
      loginLabel: 'Open Doctor Login →',
      createHref: '/app#/start',
      createLabel: 'Create Account',
      img: 'landing-assets/screens/doctor-dashboard.png',
      alt: 'ConsultOne AI Doctor Clinical Workspace screenshot',
    },
    admin: {
      badge: 'Hospital Command Center',
      title: 'Live hospital intelligence, SLA governance & audits',
      desc: 'Track check-in-to-review speed, 1:1 primary nurse assignments, department workload, doctor verification, and immutable MongoDB audit trails.',
      points: [
        'Real-time operational metrics isolated cleanly from Demo Mode data',
        '1-to-1 primary nurse assignment & clinician verification queues',
        'Searchable audit trail of logins, consent updates, and escalations',
      ],
      loginHref: '/app#/login?role=admin',
      loginLabel: 'Open Admin Login →',
      createHref: '/app#/start',
      createLabel: 'Create Account',
      img: 'landing-assets/screens/admin-dashboard.png',
      alt: 'ConsultOne AI Hospital Admin Command Center screenshot',
    },
  };

  // Dropdown + Mobile Drawer
  const navLoginBtn = document.getElementById('navLoginBtn');
  const navLoginDropdown = document.getElementById('navLoginDropdown');
  if (navLoginBtn && navLoginDropdown) {
    navLoginBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      const open = navLoginDropdown.classList.toggle('is-open');
      navLoginBtn.setAttribute('aria-expanded', String(open));
    });
    document.addEventListener('click', () => {
      navLoginDropdown.classList.remove('is-open');
      navLoginBtn.setAttribute('aria-expanded', 'false');
    });
  }

  const mobileMenuBtn = document.getElementById('mobileMenuBtn');
  const mobileDrawer = document.getElementById('mobileDrawer');
  if (mobileMenuBtn && mobileDrawer) {
    mobileMenuBtn.addEventListener('click', () => {
      const nextHidden = !mobileDrawer.hidden;
      mobileDrawer.hidden = nextHidden;
      mobileMenuBtn.setAttribute('aria-expanded', String(!nextHidden));
    });
    mobileDrawer.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => {
        mobileDrawer.hidden = true;
        mobileMenuBtn.setAttribute('aria-expanded', 'false');
      });
    });
  }

  // Interactive Role Showcase Tabs
  const tabs = document.querySelectorAll('.role-tab');
  const badgeEl = document.getElementById('panelBadge');
  const titleEl = document.getElementById('panelTitle');
  const descEl = document.getElementById('panelDesc');
  const pointsEl = document.getElementById('panelPoints');
  const linkEl = document.getElementById('panelLoginLink');
  const createEl = document.getElementById('panelCreateLink');
  const imgEl = document.getElementById('panelImage');

  tabs.forEach((tab) => {
    tab.addEventListener('click', () => {
      const key = tab.getAttribute('data-role');
      const data = ROLE_DATA[key];
      if (!data) return;

      tabs.forEach((t) => {
        const active = t === tab;
        t.classList.toggle('is-active', active);
        t.setAttribute('aria-selected', String(active));
      });

      badgeEl.textContent = data.badge;
      titleEl.textContent = data.title;
      descEl.textContent = data.desc;
      pointsEl.innerHTML = data.points.map((p) => `<li>${p}</li>`).join('');
      linkEl.href = data.loginHref;
      linkEl.textContent = data.loginLabel;
      if (createEl && data.createHref) {
        createEl.href = data.createHref;
        createEl.textContent = data.createLabel;
      }
      imgEl.src = data.img;
      imgEl.alt = data.alt;
    });
  });

  // Scroll Reveal Animations (respects prefers-reduced-motion)
  const prefersReduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const reveals = document.querySelectorAll('.reveal');
  if (prefersReduced || !('IntersectionObserver' in window)) {
    reveals.forEach((el) => el.classList.add('is-visible'));
  } else {
    const obs = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            obs.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.1 }
    );
    reveals.forEach((el) => obs.observe(el));
  }

  // Lazy-Load Procedural 3D Clinical Equilibrium Scene (Desktop / Tablet, WebGL capable, no reduced-motion)
  async function init3DHero() {
    const stage = document.getElementById('sculptureStage');
    const canvas = document.getElementById('hero3dCanvas');
    if (!stage || !canvas || prefersReduced || window.innerWidth < 768) return;

    // Confirm WebGL availability before importing Three.js
    const testGl = canvas.getContext('webgl2') || canvas.getContext('webgl');
    if (!testGl) return;

    try {
      const THREE = await import('https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.min.js');
      const renderer = new THREE.WebGLRenderer({
        canvas,
        antialias: true,
        alpha: true,
        powerPreference: 'high-performance',
      });
      renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
      renderer.shadowMap.enabled = true;
      renderer.shadowMap.type = THREE.PCFSoftShadowMap;

      const scene = new THREE.Scene();
      const camera = new THREE.PerspectiveCamera(34, stage.clientWidth / stage.clientHeight, 0.1, 40);
      camera.position.set(0, 0.35, 7.6);

      // Soft studio lighting matching Future Clinic white & lavender aesthetic
      scene.add(new THREE.AmbientLight(0xf6f3ff, 1.4));
      const keyLight = new THREE.DirectionalLight(0xffffff, 2.2);
      keyLight.position.set(3.8, 5.5, 4.5);
      keyLight.castShadow = true;
      keyLight.shadow.mapSize.set(512, 512);
      scene.add(keyLight);

      const rimLight = new THREE.DirectionalLight(0x9aa9ff, 1.15);
      rimLight.position.set(-4.5, 2.0, -3.5);
      scene.add(rimLight);

      // Soft shadow floor
      const floor = new THREE.Mesh(
        new THREE.CircleGeometry(3.2, 48),
        new THREE.ShadowMaterial({ color: 0x3b4170, opacity: 0.14 })
      );
      floor.rotation.x = -Math.PI / 2;
      floor.position.y = -1.75;
      floor.receiveShadow = true;
      scene.add(floor);

      const sculpture = new THREE.Group();
      scene.add(sculpture);

      // Top minimal bar
      const bar = new THREE.Mesh(
        new THREE.CapsuleGeometry(0.04, 3.2, 6, 12),
        new THREE.MeshStandardMaterial({ color: 0xd9d5eb, roughness: 0.35, metalness: 0.15 })
      );
      bar.rotation.z = Math.PI / 2;
      bar.position.y = 1.65;
      sculpture.add(bar);

      const pearlMat = new THREE.MeshPhysicalMaterial({
        color: 0xf7f5fe,
        roughness: 0.18,
        metalness: 0.05,
        clearcoat: 0.65,
        clearcoatRoughness: 0.16,
      });
      const blueMat = new THREE.MeshPhysicalMaterial({
        color: 0x5669d8,
        roughness: 0.18,
        metalness: 0.08,
        clearcoat: 0.8,
        clearcoatRoughness: 0.14,
      });
      const wireMat = new THREE.MeshStandardMaterial({ color: 0xa7abc4, roughness: 0.5 });

      const pivots = [];
      const sphereRadius = 0.36;
      const rodLength = 2.45;
      const xs = [-1.44, -0.72, 0, 0.72, 1.44];

      xs.forEach((x, idx) => {
        const pivot = new THREE.Group();
        pivot.position.set(x, 1.65, 0);

        const wire = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.012, rodLength, 8), wireMat);
        wire.position.y = -rodLength / 2;
        pivot.add(wire);

        const mat = idx === 0 || idx === 4 ? blueMat : pearlMat;
        const sphere = new THREE.Mesh(new THREE.SphereGeometry(sphereRadius, 32, 32), mat);
        sphere.position.y = -rodLength;
        sphere.castShadow = true;
        pivot.add(sphere);

        sculpture.add(pivot);
        pivots.push(pivot);
      });

      // Delicate orbital CareLoop rings
      const ringMat = new THREE.MeshStandardMaterial({
        color: 0xbec4eb,
        roughness: 0.4,
        metalness: 0.1,
        transparent: true,
        opacity: 0.75,
      });
      const ring1 = new THREE.Mesh(new THREE.TorusGeometry(2.35, 0.016, 12, 96), ringMat);
      ring1.rotation.set(Math.PI * 0.44, -0.18, 0.1);
      ring1.position.y = -0.35;
      sculpture.add(ring1);

      const ring2 = new THREE.Mesh(new THREE.TorusGeometry(2.05, 0.012, 12, 84), ringMat);
      ring2.rotation.set(Math.PI * 0.48, 0.22, -0.08);
      ring2.position.y = -0.35;
      sculpture.add(ring2);

      // Orbiting telemetry node
      const node = new THREE.Mesh(
        new THREE.SphereGeometry(0.085, 18, 18),
        new THREE.MeshStandardMaterial({ color: 0x0d9488, roughness: 0.25 })
      );
      ring1.add(node);

      let targetRx = 0;
      let targetRy = 0;
      stage.addEventListener('pointermove', (ev) => {
        const rect = stage.getBoundingClientRect();
        const nx = (ev.clientX - rect.left) / rect.width - 0.5;
        const ny = (ev.clientY - rect.top) / rect.height - 0.5;
        targetRy = nx * 0.28;
        targetRx = ny * 0.14;
      });
      stage.addEventListener('pointerleave', () => {
        targetRx = 0;
        targetRy = 0;
      });

      function resize() {
        const w = stage.clientWidth;
        const h = stage.clientHeight;
        if (w <= 0 || h <= 0) return;
        renderer.setSize(w, h, false);
        camera.aspect = w / h;
        camera.updateProjectionMatrix();
      }
      resize();
      window.addEventListener('resize', resize);

      stage.classList.add('has-webgl');

      const clock = new THREE.Clock();
      function animate() {
        requestAnimationFrame(animate);
        const t = clock.getElapsedTime();
        const wave = Math.sin(t * 2.1);

        // Newton's cradle alternating swing
        pivots[0].rotation.z = wave > 0 ? -wave * 0.34 : 0;
        pivots[4].rotation.z = wave < 0 ? -wave * 0.34 : 0;
        pivots[1].rotation.z = wave * 0.012;
        pivots[3].rotation.z = wave * 0.012;

        ring1.rotation.z = t * 0.16;
        ring2.rotation.z = -t * 0.11;
        node.position.set(Math.cos(t * 0.7) * 2.35, Math.sin(t * 0.7) * 2.35, 0);

        sculpture.rotation.y += (targetRy - sculpture.rotation.y) * 0.06;
        sculpture.rotation.x += (targetRx - sculpture.rotation.x) * 0.06;
        renderer.render(scene, camera);
      }
      animate();
    } catch (_) {
      // Keep studio SVG fallback cleanly active if Three.js cannot load
    }
  }

  if ('requestIdleCallback' in window) {
    window.requestIdleCallback(init3DHero, { timeout: 900 });
  } else {
    window.addEventListener('load', init3DHero);
  }
})();
