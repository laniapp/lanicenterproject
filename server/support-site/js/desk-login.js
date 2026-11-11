(function () {
  var form = document.getElementById('desk-login');
  if (!form) return;
  var error = document.getElementById('login-error');
  form.addEventListener('submit', function (event) {
    event.preventDefault();
    error.textContent = '';
    var button = form.querySelector('button');
    button.disabled = true;
    fetch('/auth/sign_in', {
      method: 'POST',
      credentials: 'same-origin',
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        email: form.email.value.trim(),
        password: form.password.value,
      }),
    }).then(function (res) {
      var headers = {};
      ['access-token', 'client', 'uid', 'expiry', 'token-type'].forEach(function (key) {
        var value = res.headers.get(key);
        if (value) headers[key] = value;
      });
      return res.json().then(function (data) {
        return { ok: res.ok, status: res.status, data: data, headers: headers };
      });
    }).then(function (result) {
      button.disabled = false;
      if (!result.ok || !result.headers['access-token']) {
        var kurdish = document.documentElement.lang !== 'en';
        error.textContent = kurdish
          ? 'ئیمەیل یان وشەی نهێنی هەڵەیە.'
          : 'Email or password is wrong.';
        return;
      }
      var maxAge = 60 * 60 * 24 * 14;
      document.cookie = 'cw_d_session_info=' + encodeURIComponent(JSON.stringify(result.headers)) + '; Path=/; Max-Age=' + maxAge + '; SameSite=Lax';
      var accounts = result.data && result.data.data && result.data.data.accounts;
      var id = accounts && accounts[0] && accounts[0].id;
      window.location = '/app/accounts/' + (id || 2) + '/dashboard';
    }).catch(function () {
      button.disabled = false;
      error.textContent = document.documentElement.lang === 'en'
        ? 'Could not reach the desk. Try again.'
        : 'نەتوانرا بچیتە ژوورەوە. دووبارە هەوڵ بدە.';
    });
  });
})();
