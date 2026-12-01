import SubmitButton from "@/app/components/feedback/submit-button";
import AuthCard from "@/app/components/auth-card";
import Link from "next/link";
import {register} from "@/app/actions/auth";
import NewPasswordFields from "./password-fields";

const errors:Record<string,string>={invalid:"Check the form and use matching passwords of at least 12 characters.",failed:"We could not create the account. Check the details and try again.",configuration:"Registration is unavailable."};
export default async function SubscribeRegistration({searchParams}:{searchParams:Promise<{error?:string;role?:string}>}){
 const {error,role}=await searchParams;
 return <AuthCard><h1>Create account</h1>
   <p>Register as a subscriber. Anime partners can also apply here.</p>
   {error&&<p className="an-console-message" role="alert">{errors[error]??errors.failed}</p>}
   <form action={register}>
    <label>Account type<select name="account_type" defaultValue={role==="licensor" || role==="prime_producer" ? role : "subscriber"}>
     <option value="subscriber">Subscriber</option>
     <option value="licensor">Licensor</option>
     <option value="prime_producer">Prime producer</option>
    </select></label>
    <label htmlFor="an-email">Email address<input id="an-email" name="email" type="email" autoComplete="email" maxLength={254} required/></label>
    <NewPasswordFields/>
    <SubmitButton pendingLabel="Creating account…">Create account</SubmitButton>
   </form>
   <p>Prepaid access is purchased separately.</p>
   <Link href="/login">Already have an account? Sign in</Link>
  </AuthCard>;
}
