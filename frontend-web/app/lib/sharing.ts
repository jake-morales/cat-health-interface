// Shared management of cats: the parents who manage a cat, invites sent to add more,
// and the invites the current user has received.
import { API_BASE, getToken } from "~/lib/auth";

export interface CatMember {
  user_id: string;
  email: string;
}

/** An invite as the cat's parents see it. Accepted invites disappear and become members. */
export interface SentInvite {
  id: string;
  email: string;
  status: "pending" | "declined";
  invited_by: string | null;
  created_at: string;
  responded_at: string | null;
}

/** An invite addressed to the current user. */
export interface ReceivedInvite {
  id: string;
  cat_id: string;
  cat_name: string;
  invited_by: string | null;
  created_at: string;
}

function authed(init: RequestInit = {}): RequestInit {
  return {
    ...init,
    headers: {
      ...(init.headers ?? {}),
      Authorization: `Bearer ${getToken()}`,
    },
  };
}

function jsonBody(method: string, body: unknown): RequestInit {
  return authed({ method, headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
}

export function fetchCatMembers(catId: string): Promise<Response> {
  return fetch(`${API_BASE}/cats/${catId}/members`, authed());
}

export function removeCatMember(catId: string, userId: string): Promise<Response> {
  return fetch(`${API_BASE}/cats/${catId}/members/${userId}`, authed({ method: "DELETE" }));
}

export function fetchSentInvites(catId: string): Promise<Response> {
  return fetch(`${API_BASE}/cats/${catId}/invites`, authed());
}

/**
 * Invites a parent by email. The server answers the same whether or not an account exists
 * for the email, so the UI always reports the invite as sent.
 */
export function sendInvite(catId: string, email: string): Promise<Response> {
  return fetch(`${API_BASE}/cats/${catId}/invites`, jsonBody("POST", { email }));
}

/** Revokes a pending invite or dismisses a declined one. */
export function deleteSentInvite(catId: string, inviteId: string): Promise<Response> {
  return fetch(`${API_BASE}/cats/${catId}/invites/${inviteId}`, authed({ method: "DELETE" }));
}

export function fetchReceivedInvites(): Promise<Response> {
  return fetch(`${API_BASE}/invites/`, authed());
}

export function respondToInvite(inviteId: string, answer: "accept" | "decline"): Promise<Response> {
  return fetch(`${API_BASE}/invites/${inviteId}/${answer}`, authed({ method: "POST" }));
}
