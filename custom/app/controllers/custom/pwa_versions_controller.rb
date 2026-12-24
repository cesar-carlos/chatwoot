class Custom::PwaVersionsController < PublicController
  def show
    no_store
    render json: { version: Rails.root.join('custom/PWA_VERSION').read.strip }
  end
end
