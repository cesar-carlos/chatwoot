# Public links deliberately expose only files explicitly uploaded to the library.
# Never expose storage signed IDs: deletion must revoke the public endpoint immediately.
class Custom::PublicMediaLibraryController < ActiveStorage::BaseController
  include ActiveStorage::Streaming
  include ActiveStorage::DisableSession

  def show
    item = MediaLibraryItem.joins(:account).with_attached_file.find_by!(public_token: params[:token])
    blob = item.file.blob
    set_public_headers
    disposition = blob.content_type == 'application/pdf' ? 'attachment' : 'inline'
    if request.headers['Range'].present?
      send_blob_byte_range_data(blob, request.headers['Range'], disposition: disposition)
    else
      response.headers['Content-Length'] = blob.byte_size.to_s
      send_blob_stream(blob, disposition: disposition)
    end
  rescue ActiveRecord::RecordNotFound, ActiveStorage::FileNotFoundError
    head :not_found
  end

  private

  def set_public_headers
    response.headers['Cache-Control'] = 'no-store'
    response.headers['X-Content-Type-Options'] = 'nosniff'
    response.headers['Content-Security-Policy'] = "default-src 'none'; sandbox"
    response.headers['Accept-Ranges'] = 'bytes'
  end
end
