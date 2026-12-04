// Dark's Tweaks panel: one small button; open, one card per tweak with its switch, status, last error and what it
// last did. State comes from darksTweaks_core (lua/ge/extensions/darksTweaks/core.lua) as 'DarksTweaksState'.
// Template copied from BeamNG.Earth's BeamNGEarthStatus app (Angular directive).
angular.module('beamng.apps')
.directive('darksTweaks', [function () {
  var BUILD = 'panel 3'   // (shown in the header and logged: tells which panel code the game is running)
  var COLORS = { ok: '#4caf50', inactive: '#ffb300', error: '#f44336', disabled: '#78808a' }
  var BOX = 'background:rgba(10,12,16,0.82);color:#eef1f4;border-radius:4px;font-size:13px;line-height:1.35;'
  return {
    template:
      '<div class="bngApp" style="width:100%;height:100%;background:transparent;box-shadow:none;overflow:visible;">' +
        '<div ng-click="open = !open" style="' + BOX + 'display:inline-flex;align-items:center;gap:8px;padding:4px 10px;cursor:pointer;user-select:none;">' +
          '<span style="width:10px;height:10px;border-radius:50%;display:inline-block;background:{{ dot() }};"></span>' +
          '<span>Dark\'s Tweaks</span><span style="opacity:.35;font-size:10px;">' + BUILD + '</span><span style="opacity:.6;">{{ open ? "▾" : "▸" }}</span>' +
        '</div>' +
        '<div ng-show="open" style="' + BOX + 'margin-top:4px;padding:6px;max-height:70vh;overflow-y:auto;width:100%;box-sizing:border-box;">' +
          '<div ng-if="!tweaks.length" style="padding:4px;opacity:.7;">Waiting for the mod\'s Lua side… (is darksTweaks_core loaded?)</div>' +
          '<div ng-repeat="t in tweaks track by t.id" style="padding:6px;border-bottom:1px solid rgba(255,255,255,0.08);">' +
            '<div style="display:flex;align-items:center;gap:8px;">' +
              '<input type="checkbox" ng-model="t.enabled" ng-change="toggle(t)" style="margin:0;cursor:pointer;">' +
              '<b style="flex:1;">{{ t.name }}</b>' +
              '<span style="font-size:11px;padding:1px 6px;border-radius:3px;background:{{ color(t.state) }};color:#101216;">{{ t.state }}</span>' +
            '</div>' +
            '<div ng-if="t.reason" style="margin-top:3px;color:{{ color(t.state) }};">{{ t.reason }}</div>' +
            '<div ng-if="t.lastApplied" style="margin-top:3px;opacity:.85;">Last: {{ t.lastApplied }} <span style="opacity:.6;">({{ t.lastAppliedAt }})</span></div>' +
            '<div ng-if="t.lastError && t.lastError !== t.reason" style="margin-top:3px;color:#f88;">Last error ({{ t.lastErrorAt }}): {{ t.lastError }}</div>' +
            '<div ng-if="t.settings.length" style="margin-top:5px;font-size:12px;">' +
              '<div ng-repeat="s in t.settings track by s.key" style="display:flex;align-items:center;gap:6px;margin-top:2px;">' +
              '<span style="opacity:.85;width:110px;" title="default {{ s.default }}">{{ s.label }}</span>' +
              '<input type="number" min="{{ s.min }}" max="{{ s.max }}" step="{{ s.step }}" ng-model="s.value" ng-model-options="{ updateOn: \'change\' }" ng-change="setSetting(t, s)" ' +
                'style="width:72px;box-sizing:border-box;background:rgba(255,255,255,0.08);color:#eef1f4;border:1px solid rgba(255,255,255,0.15);border-radius:3px;padding:1px 4px;font-size:12px;">' +
              '<span style="opacity:.55;">{{ s.unit }}</span>' +
              '</div>' +
            '</div>' +
            '<div ng-click="t.more = !t.more" style="margin-top:3px;opacity:.55;cursor:pointer;font-size:11px;">{{ t.more ? "hide details" : "details" }}</div>' +
            '<div ng-if="t.more" style="margin-top:2px;opacity:.75;font-size:12px;">{{ t.description }}</div>' +
          '</div>' +
        '</div>' +
      '</div>',
    replace: true,
    link: function (scope, element) {
      'use strict'
      scope.open = false
      scope.tweaks = []
      var more = {}   // tweak id -> details shown (kept across state pushes)

      // the game's app frame (.ui-app-host) clips its content: let the open list hang below it
      var unclipped = false
      function unclip () {
        if (unclipped) return
        var el = element && element[0]
        var host = el && el.closest ? el.closest('.ui-app-host') : null
        if (host) { host.style.overflow = 'visible'; unclipped = true }
      }

      scope.color = function (state) { return COLORS[state] || COLORS.disabled }
      scope.dot = function () {
        var worst = 'ok', any = false
        scope.tweaks.forEach(function (t) {
          if (!t.enabled) return
          any = true
          if (t.state === 'error') worst = 'error'
          else if (t.state === 'inactive' && worst !== 'error') worst = 'inactive'
        })
        return any ? COLORS[worst] : COLORS.disabled
      }
      scope.setSetting = function (t, s) {
        if (typeof s.value !== 'number' || isNaN(s.value)) return
        bngApi.engineLua('if darksTweaks_core then darksTweaks_core.setSetting(' + JSON.stringify(t.id) + ', ' + JSON.stringify(s.key) + ', ' + s.value + ') end')
      }
      scope.toggle = function (t) {
        bngApi.engineLua('if darksTweaks_core then darksTweaks_core.setEnabled(' + JSON.stringify(t.id) + ', ' + (t.enabled ? 'true' : 'false') + ') end')
      }
      scope.$watch(function () { return scope.tweaks.map(function (t) { return t.id + ':' + !!t.more }).join() }, function () {
        scope.tweaks.forEach(function (t) { more[t.id] = !!t.more })
      })

      // (Lua sends an empty table as {}, not [])
      function arr (x) { return !x ? [] : Array.isArray(x) ? x : Object.keys(x).map(function (k) { return x[k] }) }

      // a state push while a field is being edited would reset it: hold the push until the field loses focus
      var pending = null
      function editing () {
        var a = document.activeElement
        return a && a.tagName === 'INPUT' && a.type === 'number' && element[0].contains(a)
      }
      var logged = false
      function apply (data) {
        var list = arr(data && data.tweaks)
        list.forEach(function (t) { t.more = !!more[t.id]; t.settings = arr(t.settings) })
        if (!logged) {
          logged = true
          console.log('darksTweaks ' + BUILD + ': ' + list.map(function (t) { return t.id + ' ' + t.settings.length + ' settings' }).join(', '))
        }
        scope.tweaks = list
        unclip()
      }
      // Keys go to the game unless the UI asks for them: the game's own inputs call setCEFTyping on focus / blur
      // (ui/lib/int/beamng-core.js bngLinkInput). Enter commits the field.
      function typing (on) { bngApi.engineLua('if setCEFTyping then setCEFTyping(' + on + ') end') }
      element[0].addEventListener('focusin', function (e) { if (e.target.tagName === 'INPUT' && e.target.type === 'number') typing(true) })
      element[0].addEventListener('keydown', function (e) { if (e.key === 'Enter' && e.target.tagName === 'INPUT') e.target.blur() })
      scope.$on('CEFTypingLostFocus', function () { if (editing()) document.activeElement.blur() })
      element[0].addEventListener('focusout', function (e) {
        if (e.target.tagName === 'INPUT' && e.target.type === 'number') typing(false)
        setTimeout(function () {
          if (pending && !editing()) { var d = pending; pending = null; scope.$evalAsync(function () { apply(d) }) }
        }, 0)
      })
      scope.$on('DarksTweaksState', function (event, data) {
        if (editing()) { pending = data; return }
        scope.$evalAsync(function () { apply(data) })
      })

      var hello = function (on) {
        bngApi.engineLua('if darksTweaks_core then darksTweaks_core.hello(' + on + ') end')
      }
      hello(true)
      var again = setInterval(function () { hello(true) }, 3000)   // (a GE Lua reload forgets the panel)
      scope.$on('$destroy', function () { clearInterval(again); hello(false) })
    }
  }
}]);
