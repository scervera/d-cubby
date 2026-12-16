class EventMailer < ApplicationMailer
  # The code that confirms a guest's email address.
  def code(signup, code)
    @signup = signup
    @code = code
    mail(to: signup.email, subject: "Your code for #{signup.event.name}")
  end
end
