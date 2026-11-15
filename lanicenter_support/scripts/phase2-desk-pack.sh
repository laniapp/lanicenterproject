#!/usr/bin/env bash
# Phase-2 Lani Center desk pack for Chatwoot CE (CSAT, macros, hours, labels, Dashboard Apps).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONTAINER="${SUPPORT_RAILS_CONTAINER:-lanicenter-support-rails-1}"
APP_HOST="${LANI_APP_HOST:-https://support.lanicenter.com}"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Chatwoot rails container not running: $CONTAINER" >&2
  exit 1
fi

docker exec -e LANI_APP_HOST="$APP_HOST" "$CONTAINER" bundle exec rails runner '
app_host = ENV.fetch("LANI_APP_HOST", "https://support.lanicenter.com").to_s.sub(%r{/+\z}, "")
acc = Account.first
raise "No Chatwoot account" unless acc
inbox = Inbox.find_by(account_id: acc.id) || Inbox.first
raise "No inbox" unless inbox
user = User.joins(:account_users).where(account_users: { account_id: acc.id }).first || User.first

# --- CSAT ---
inbox.update!(
  csat_survey_enabled: true,
  csat_config: {
    "display_type" => "emoji",
    "message" => "How was your Lani Center support experience? / چۆن بوو؟ / كيف كانت تجربتك؟"
  }.to_json
)

# --- Auto-assign (keep on) + greeting / OOO (ckb + ar + en) ---
ooo = <<~MSG.strip
  Lani Center Support is offline right now.
  Lani Center ئێستا دەرەوەی کاتژمێری کارە.
  دعم Lani Center خارج أوقات العمل حالياً.
  We will reply when agents are back online.
MSG
greeting = <<~MSG.strip
  Welcome to Lani Center Support — how can we help?
  بەخێربێیت بۆ Lani Center — چۆن دەتوانین یارمەتیت بدەین؟
  أهلاً بك في دعم Lani Center — كيف يمكننا مساعدتك؟
MSG
inbox.update!(
  enable_auto_assignment: true,
  greeting_enabled: true,
  greeting_message: greeting,
  working_hours_enabled: true,
  out_of_office_message: ooo,
  business_name: "Lani Center"
)

# Sun=0 .. Sat=6 — open Sun–Thu 09:00–18:00 (Iraq desk), Fri–Sat closed
WorkingHour.where(inbox_id: inbox.id).delete_all
(0..6).each do |dow|
  closed = [5, 6].include?(dow) # Fri/Sat
  WorkingHour.create!(
    inbox_id: inbox.id,
    account_id: acc.id,
    day_of_week: dow,
    closed_all_day: closed,
    open_all_day: false,
    open_hour: closed ? 0 : 9,
    open_minutes: 0,
    close_hour: closed ? 0 : 18,
    close_minutes: 0
  )
end

# --- Canned replies (macros) ---
macros = [
  ["hello", "Hello! Thanks for contacting Lani Center. How can we help today?\nسڵاو! سوپاس بۆ پەیوەندیکردن بە Lani Center.\nمرحباً! شكراً لتواصلك مع Lani Center."],
  ["order", "Please share your order ID and we will check the status right away.\nتکایە ناسنامەی داواکاری بنێرە تا دۆخەکەی بپشکنین.\nمن فضلك أرسل رقم الطلب لنتحقق من حالته فوراً."],
  ["ship", "Your order is on the way. You will get a delivery update soon.\nداواکارییەکەت لە ڕێگادایە. بەم زووانە نوێکاری گەیاندن وەردەگریت.\nطلبك في الطريق. ستصلك تحديثات التوصيل قريباً."],
  ["plus", "Market Plus members get free shipping and early deals. Ask in the app under Membership.\nئەندامانی Market Plus گەیاندنی خۆڕایی و ئۆفەری زوو وەردەگرن.\nأعضاء Market Plus يحصلون على شحن مجاني وعروض مبكرة."],
  ["bye", "Glad we could help. Message us anytime — Lani Center Support.\nدڵخۆشین یارمەتیماندا. هەر کاتێک پەیاممان بنێرە — Lani Center.\nسعداء بمساعدتك. راسلنا في أي وقت — دعم Lani Center."]
]
macros.each do |code, content|
  row = CannedResponse.find_or_initialize_by(account_id: acc.id, short_code: code)
  row.content = content
  row.save!
end

# --- Labels (Chatwoot requires lowercase snake titles) ---
[
  ["vip", "Priority buyers", "#2563EB"],
  ["market_plus", "Active Market Plus membership", "#16A34A"],
  ["order_issue", "Shipping / payment / defect", "#DC2626"],
  ["new_buyer", "First-time shopper", "#64748B"]
].each do |title, desc, color|
  lab = Label.find_or_initialize_by(account_id: acc.id, title: title)
  lab.description = desc
  lab.color = color
  lab.show_on_sidebar = true
  lab.save!
end

# --- Dashboard Apps ---
apps = [
  ["Live draft", "#{app_host}/support-agent/live-draft.html"],
  ["Visitor context", "#{app_host}/support-agent/visitor-context.html"]
]
apps.each do |title, url|
  existing = DashboardApp.where(account_id: acc.id).find { |a| a.title == title }
  content = [{ "type" => "frame", "url" => url, "title" => title }]
  if existing
    existing.update!(content: content, user: user || existing.user)
  else
    begin
      DashboardApp.create!(account: acc, user: user, title: title, content: content)
    rescue => e
      warn "DashboardApp #{title}: #{e.message}"
    end
  end
end

# csat_config as Hash if column is jsonb/json
begin
  inbox.update_column(:csat_survey_enabled, true)
rescue => e
  warn e.message
end

puts "OK account=#{acc.id} inbox=#{inbox.id} csat=#{inbox.reload.csat_survey_enabled} macros=#{CannedResponse.where(account_id: acc.id).count} labels=#{Label.where(account_id: acc.id).count} apps=#{DashboardApp.where(account_id: acc.id).count} hours=#{WorkingHour.where(inbox_id: inbox.id).count}"
'
