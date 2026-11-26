.pragma library

// The status line (the panel's header) and the icon's tooltip, shared by
// Panel.qml and Indicator.qml so they always say the same thing. `t` looks up
// a string in i18n/en.json; `clock` formats a time the way the panel does.
// What happens next comes from the service (Model.statusAt): the next time
// the screen really warms or clears, not when a hold happens to expire.

function line(service, t, clock) {
  if (!service) return t("status.off")
  if (service.previewing) return t("status.preview")
  // Something else set the temperature (Omarchy's Night Light, usually): say
  // so, and when Locus takes over again, rather than what Locus would show.
  if (service.elsewhere) {
    // When Locus takes over by itself: the plan's next real on/off flip.
    var until = service.elsewhereUntil || 0
    if (service.elsewhereOff)
      return until ? t("status.elsewhereOffUntil").arg(clock(until)) : t("status.elsewhereOff")
    return until ? t("status.elsewhereUntil").arg(service.actualTemp).arg(clock(until))
      : t("status.elsewhere").arg(service.actualTemp)
  }
  if (service.pausedNow)
    return service.frontLabel !== "" ? t("status.paused").arg(service.frontLabel) : t("status.pausedPlain")
  var status = service.status
  if (status.kind === "movieUntil") return t("status.movieUntil").arg(clock(status.at))
  if (status.kind === "warmUntil") return t("status.warmUntil").arg(clock(status.at))
  if (status.kind === "warm") return t("status.warm")
  if (status.kind === "warmsAt") return t("status.warmsAt").arg(clock(status.at))
  return t("status.off")
}

// The panel header's line is one elided line (Omarchy's PanelHero meta): for
// a line that wouldn't fit there ("Set elsewhere to 4000K until 6:42 PM",
// "Paused for" a long app name), a short one, and the panel shows the whole
// line under the header. Null when the line itself is short.
function headline(service, t) {
  if (!service || service.previewing) return null
  if (service.elsewhere) return service.elsewhereOff ? t("status.elsewhereOff") : t("status.elsewhereShort")
  if (service.pausedNow && service.frontLabel !== "") return t("status.pausedPlain")
  return null
}

function tooltip(service, t, clock, kelvin) {
  var text = line(service, t, clock)
  // No service (Locus disabled under the indicators route): right-click can't
  // do anything, so don't offer it (R4-FF4).
  if (!service) return text
  if (service.nightOn && !service.elsewhere) text = t("tooltip.withKelvin").arg(text).arg(kelvin)
  return (service.locusOn ? t("tooltip.turnOff") : t("tooltip.turnOn")).arg(text)
}
