(function () {
  var login = document.getElementById('panel-login');
  var reset = document.getElementById('panel-reset');
  var password = document.getElementById('panel-password');
  var path = location.pathname.replace(/\/$/, '');

  function show(panel) {
    [login, reset, password].forEach(function (node) {
      if (!node) return;
      node.hidden = node !== panel;
    });
  }

  if (path.indexOf('/password/edit') !== -1) show(password);
  else if (path.indexOf('/reset') !== -1 || path.indexOf('/password') !== -1) show(reset);
  else show(login);

  function kurdish() {
    return document.documentElement.lang !== 'en';
  }

  function fail(node, ku, en) {
    node.textContent = kurdish() ? ku : en;
  }

  var loginForm = document.getElementById('desk-login');
  if (loginForm) {
    var loginError = document.getElementById('login-error');
    loginForm.addEventListener('submit', function (event) {
      event.preventDefault();
      loginError.textContent = '';
      var button = loginForm.querySelector('button');
      button.disabled = true;
      fetch('/auth/sign_in', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email: loginForm.email.value.trim(),
          password: loginForm.password.value,
        }),
      }).then(function (res) {
        var headers = {};
        ['access-token', 'client', 'uid', 'expiry', 'token-type'].forEach(function (key) {
          var value = res.headers.get(key);
          if (value) headers[key] = value;
        });
        return res.json().catch(function () { return {}; }).then(function (data) {
          return { ok: res.ok, data: data, headers: headers };
        });
      }).then(function (result) {
        button.disabled = false;
        if (!result.ok || !result.headers['access-token']) {
          fail(loginError, 'ئیمەیل یان وشەی نهێنی هەڵەیە.', 'Email or password is wrong.');
          return;
        }
        var maxAge = 60 * 60 * 24 * 14;
        document.cookie = 'cw_d_session_info=' + encodeURIComponent(JSON.stringify(result.headers)) + '; Path=/; Max-Age=' + maxAge + '; SameSite=Lax';
        var accounts = result.data && result.data.data && result.data.data.accounts;
        var id = accounts && accounts[0] && accounts[0].id;
        window.location = '/app/accounts/' + (id || 2) + '/dashboard';
      }).catch(function () {
        button.disabled = false;
        fail(loginError, 'نەتوانرا بچیتە ژوورەوە. دووبارە هەوڵ بدە.', 'Could not reach the desk. Try again.');
      });
    });
  }

  var resetForm = document.getElementById('desk-reset');
  if (resetForm) {
    var resetError = document.getElementById('reset-error');
    var resetOk = document.getElementById('reset-ok');
    resetForm.addEventListener('submit', function (event) {
      event.preventDefault();
      resetError.textContent = '';
      resetOk.textContent = '';
      var button = resetForm.querySelector('button');
      button.disabled = true;
      fetch('/auth/password', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: resetForm.email.value.trim() }),
      }).then(function (res) {
        button.disabled = false;
        if (res.status >= 500) {
          fail(resetError, 'نەتوانرا بنێردرێت. دووبارە هەوڵ بدە.', 'Could not send it. Try again.');
          return;
        }
        fail(resetOk, 'ئەگەر ئەم ئیمەیلە تۆمار بێت، ڕێنماییەکەت دەگات.', 'If this email is registered, the steps are on the way.');
      }).catch(function () {
        button.disabled = false;
        fail(resetError, 'نەتوانرا بنێردرێت. دووبارە هەوڵ بدە.', 'Could not send it. Try again.');
      });
    });
  }

  var passwordForm = document.getElementById('desk-password');
  if (passwordForm) {
    var passwordError = document.getElementById('password-error');
    passwordForm.addEventListener('submit', function (event) {
      event.preventDefault();
      passwordError.textContent = '';
      var token = new URLSearchParams(location.search).get('reset_password_token') || '';
      if (!token) {
        fail(passwordError, 'بەستەری گۆڕینەکە تەواو نییە. داوای بەستەرێکی نوێ بکە.', 'This reset link is incomplete. Ask for a new one.');
        return;
      }
      if (passwordForm.password.value !== passwordForm.password2.value) {
        fail(passwordError, 'دوو وشەکە وەک یەک نین.', 'The two passwords do not match.');
        return;
      }
      var button = passwordForm.querySelector('button');
      button.disabled = true;
      fetch('/auth/password', {
        method: 'PUT',
        credentials: 'same-origin',
        headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
        body: JSON.stringify({
          reset_password_token: token,
          password: passwordForm.password.value,
          password_confirmation: passwordForm.password2.value,
        }),
      }).then(function (res) {
        button.disabled = false;
        if (!res.ok) {
          fail(passwordError, 'وشەی نهێنی پەسەند نەکرا. پیت و ژمارە و نیشانەیەکی تایبەتی تێدا بنووسە.', 'Password was not accepted. Use a letter, a number, and a symbol.');
          return;
        }
        window.location = '/app/login';
      }).catch(function () {
        button.disabled = false;
        fail(passwordError, 'نەتوانرا پاشەکەوت بکرێت. دووبارە هەوڵ بدە.', 'Could not save it. Try again.');
      });
    });
  }
})();
