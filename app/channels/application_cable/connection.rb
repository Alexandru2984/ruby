module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      set_current_user || reject_unauthorized_connection
    end

    private
      # Same rules as Authentication#find_session_by_cookie: an expired
      # session, or one still waiting for its second factor, is not signed in.
      def set_current_user
        session = Session.active.includes(:user).find_by(id: cookies.signed[:session_id])
        self.current_user = session.user if session&.verified_for_two_factor?
      end
  end
end
