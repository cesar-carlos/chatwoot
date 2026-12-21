# frozen_string_literal: true

# The provider can emit SendMessage before returning the ID to the HTTP caller.
# Sends share a session lock, without holding a transaction across network I/O.
# Echoes retry through the webhook job until all sends for this contact have committed.
module Custom::Whatsapp::EvolutionGo::OutboundSync
  NAMESPACE = 734_921_118

  module_function

  def sending(contact_inbox_id)
    key = lock_key(contact_inbox_id)
    Message.connection_pool.with_connection do |connection|
      connection.execute("SELECT pg_advisory_lock_shared(#{key})")
      begin
        yield
      ensure
        connection.execute("SELECT pg_advisory_unlock_shared(#{key})")
      end
    end
  end

  def receiving(contact_inbox_id)
    Message.uncached do
      Message.transaction do
        acquired = Message.connection.select_value("SELECT pg_try_advisory_xact_lock(#{lock_key(contact_inbox_id)})")
        raise MutexApplicationJob::LockAcquisitionError, 'Evolution Go send in progress' unless acquired

        yield
      end
    end
  end

  def lock_key(id)
    "#{NAMESPACE}, #{Integer(id) % 2_147_483_647}"
  end
end
