import { useSyncExternalStore } from "react";
let email:string|null=null;
const listeners=new Set<()=>void>();
export function publishAuth(value:string|null){email=value;listeners.forEach(listener=>listener())}
export function useAuthStatus(){return useSyncExternalStore(listener=>{listeners.add(listener);return()=>listeners.delete(listener)},()=>email,()=>null)}
