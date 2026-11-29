import SubmitButton from "@/app/components/feedback/submit-button";
import AuthCard from "@/app/components/auth-card";
import Link from "next/link";
import {register} from "@/app/actions/auth";
import NewPasswordFields from "./password-fields";

const errors:Record<string,string>={invalid:"Check the form and use matching passwords of at least 12 characters.",failed:"We could not create the account. Check the details and try again.",configuration:"Registration is unavailable."};
export default async function SubscribeRegistration({searchParams}:{searchParams:Promise<{error?:string}>}){
 const {error}=await searchParams;
 return <AuthCard><h1>Create account</h1>
   <p>Register as a subscriber. Production partners join by invitation.</p>
   {error&&<p className="an-console-message" role="alert">{errors[error]??errors.failed}</p>}
   <form action={register}>
    <input type="hidden" name="account_type" value="subscriber"/>
    <label htmlFor="an-name">Your display name<input id="an-name" name="display_name" autoComplete="name" minLength={2} maxLength={80} required/></label>
    <label htmlFor="an-email">Email address<input id="an-email" name="email" type="email" autoComplete="email" maxLength={254} required/></label>
    <NewPasswordFields/>
    <SubmitButton pendingLabel="Creating subscriber account…">Create subscriber account</SubmitButton>
   </form>
   <p>Prepaid access is purchased separately.</p>
   <Link href="/login">Already have an account? Sign in</Link>
  </AuthCard>;
}
