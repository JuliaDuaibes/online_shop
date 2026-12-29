const { z } = require("zod");

const MIN_PASSWORD_LENGTH = 12;

// Python counts Unicode code points, not UTF-16 code units.
const password = z.string().min(1).refine(value => Array.from(value).length <= 256);
const MAX_PROFILE_IMAGE_BYTES = 2 * 1024 * 1024;

// Validate login credentials
const Credentials = z.strictObject({
    email: z.string()
        .max(254)
        .trim()
        .toLowerCase()
        .regex(
            /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]{1,64}@[a-z0-9-]+(?:\.[a-z0-9-]+)+$/,
            "Enter a valid email address"
        ),

    password
});

// Define the user schema
const User = z.object({
    id: z.number().int(),
    email: z.string(),
    role: z.enum(["admin", "customer"])
});

// Define the account session schema
const AccountSession = User.extend({
    photo: z.string().nullable().default(null)
});

// Validate profile fields
const ProfileFields = z.strictObject({
    full_name: z.string().trim().max(150),
    phone: z.string().trim().max(40)
});

const Registration = Credentials.extend({
    full_name: z.string().trim().min(1).refine(value => Array.from(value).length <= 150),
    phone: z.string().trim().min(1).refine(value => Array.from(value).length <= 40),
    password: password.refine(value => Array.from(value).length >= MIN_PASSWORD_LENGTH),
    confirm_password: z.string().refine(value => Array.from(value).length <= 256)
});

// Validate profile updates
const ProfileEdit = ProfileFields.extend({
    photo: z.string().trim()
        .max(4 * Math.ceil(MAX_PROFILE_IMAGE_BYTES / 3))
        .nullable()
        .default(null)
});

// Define the profile response
const Profile = ProfileFields.extend({
    email: z.string(),
    photo: z.string().nullable().default(null)
});

// Validate password change requests
const PasswordChange = z.strictObject({
    current_password: password,
    new_password: password.refine(value => Array.from(value).length >= MIN_PASSWORD_LENGTH)
});

module.exports = {
    Credentials,
    Registration,
    User,
    AccountSession,
    ProfileFields,
    ProfileEdit,
    Profile,
    PasswordChange,
    MIN_PASSWORD_LENGTH,
    MAX_PROFILE_IMAGE_BYTES
};