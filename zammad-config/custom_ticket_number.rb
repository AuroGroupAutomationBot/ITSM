# ─────────────────────────────────────────────────────────────
# Custom Ticket Number Generator for Zammad
# Format: TXXXXX-YY (e.g., T00001-26, T00042-26)
#
# Place this file at:
#   /opt/zammad/config/initializers/custom_ticket_number.rb
#
# The Docker Compose mounts this file automatically.
# ─────────────────────────────────────────────────────────────

module CustomTicketNumber
  def self.generate
    current_year = Time.zone.now.strftime('%y') # "26" for 2026

    # Get or reset the counter for the current year
    counter_key = "ticket_number_counter_#{current_year}"
    counter = Setting.get(counter_key) || 0
    counter += 1
    Setting.set(counter_key, counter)

    # Format: T00001-26
    "T#{counter.to_s.rjust(5, '0')}-#{current_year}"
  end
end

# Override Zammad's default ticket number generation
# This hooks into the Ticket model's number assignment
Rails.application.config.after_initialize do
  Ticket::Number.module_eval do
    def self.generate
      CustomTicketNumber.generate
    end
  end
end
