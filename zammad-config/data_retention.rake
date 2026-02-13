# ─────────────────────────────────────────────────────────────
# Data Retention Rake Task for Zammad
# Archives tickets older than 15 months to GCS
#
# Place at: /opt/zammad/lib/tasks/data_retention.rake
# Run via: bundle exec rake zammad:archive_old_tickets
# ─────────────────────────────────────────────────────────────

namespace :zammad do
  desc "Archive tickets older than 15 months (closed tickets only)"
  task archive_old_tickets: :environment do
    cutoff_date = 15.months.ago

    # Only archive completed/closed tickets past the retention period
    tickets = Ticket.where("updated_at < ?", cutoff_date)
                    .where(state_id: Ticket::State.find_by(name: 'closed').id)

    archived_count = 0
    error_count = 0

    Rails.logger.info("Starting data retention cleanup — cutoff: #{cutoff_date}")

    tickets.find_each(batch_size: 100) do |ticket|
      begin
        # Export ticket data (metadata + articles) to GCS bucket
        # TicketArchiver is a custom class that must be implemented
        # to serialize ticket data and upload to GCS
        if defined?(TicketArchiver)
          TicketArchiver.export_to_gcs(ticket)
        else
          Rails.logger.warn("TicketArchiver not defined — skipping GCS export for Ticket##{ticket.id}")
        end

        # Delete associated attachments from active storage
        ticket.articles.each do |article|
          article.attachments.each do |attachment|
            begin
              Store.remove_item(attachment.id)
            rescue => e
              Rails.logger.error("Failed to remove attachment #{attachment.id}: #{e.message}")
            end
          end
        end

        # Mark as archived (soft delete using 'removed' state)
        removed_state = Ticket::State.find_by(name: 'removed')
        if removed_state
          ticket.update!(
            state_id: removed_state.id,
            note: "Archived on #{Time.zone.now.strftime('%Y-%m-%d')} per 15-month retention policy"
          )
          archived_count += 1
        else
          Rails.logger.error("'removed' state not found — cannot archive Ticket##{ticket.id}")
          error_count += 1
        end
      rescue => e
        Rails.logger.error("Failed to archive Ticket##{ticket.id}: #{e.message}")
        error_count += 1
      end
    end

    summary = "Data retention complete: #{archived_count} tickets archived, #{error_count} errors"
    Rails.logger.info(summary)
    puts summary
  end
end
