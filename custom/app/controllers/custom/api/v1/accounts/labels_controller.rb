module Custom::Api::V1::Accounts::LabelsController
  def destroy
    # Capture the association cleanup cutoff only after active label writers finish.
    @label.with_lock { super }
  end
end
